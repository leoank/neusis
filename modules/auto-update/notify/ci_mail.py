"""neusis-ci-mail: write the mail about a failed CI run, for neusis-notify.

    neusis-ci-mail --title T --message M [--details D] --out DIR

writes DIR/subject, DIR/text and DIR/html. T, M and D are what the alert says
without it (.github/scripts/alert.sh), D only shown when no failed job could
be read. The rest comes from the environment:

  GH_REPO GH_TOKEN GITHUB_RUN_ID   the run, which GitHub's API is asked about
  ALERT_JOBS    1: name the run's failed jobs, with what their logs say
  ALERT_HELD    the entry of a held group in `neusis update promote`'s report
  ALERT_PLAN    a file with the promotion plan, for the hosts of that group
  ALERT_EFFECT  what the failure means for the machines (not with ALERT_HELD)
  ALERT_COMMIT  the commit the run is about (not with ALERT_HELD)
  ALERT_LOG     a file with the output of a step of the job that alerts, whose
                log GitHub does not give out while the job runs
  ALERT_ISSUE   the URL of the alert's issue

What cannot be fetched is left out, and the mail says so. Logs, commit
messages and names are untrusted: they are escaped, and a line that looks as
if it held a secret is dropped.
"""

import argparse
import html
import json
import os
import pathlib
import re
import sys
import time
import urllib.request

MAX_LOG = 64 * 1024 * 1024
# read of a log: its end, and the start of a line, or the patterns take minutes
MAX_READ = 8 * 1000 * 1000
MAX_WIDTH = 1000
MAX_JOBS = 6  # with an excerpt; the others are named
MAX_PARTS = 4
MAX_LINES = 8
MAX_LINE = 300
# alert.sh gives up on this program after some minutes: stop fetching before
DEADLINE = time.monotonic() + 120

env = os.environ.get
server = env("GITHUB_SERVER_URL") or "https://github.com"
api = env("GITHUB_API_URL") or "https://api.github.com"
repo = env("GH_REPO") or ""


# --- text from elsewhere -------------------------------------------------

ESCAPES = re.compile(
    r"\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07\x1b]*(\x07|\x1b\\)?"
)
# control characters, and those that reorder or hide text
CONTROLS = re.compile(
    "[\x00-\x08\x0b-\x1f\x7f-\x9f"
    "\u200b-\u200f\u2028-\u202e\u2060-\u2069\ufeff]"
)
SECRET = re.compile(
    r"""gh[a-z]_\w{16,} | github_pat_ | tskey- | glsa_ | \bsk-\w | \bxox[a-z]-
    | AGE-SECRET-KEY | -----(BEGIN|END)\s
    | x-access-token: | authorization: | \bbearer\s+\S{8} | \bAKIA[0-9A-Z]{16}
    | ://[^/\s@]+:[^/\s@]+@ | \beyJ[\w-]{10,}\.
    | (pass(word|wd|phrase)?|secret|token|key)s?["']?\s*[=:]\s*
      ["']?(?!\*)[^\s"']{8,}
    | ^\s*(>\s*)?[A-Za-z0-9+/=]{40,}\s*$""",
    re.IGNORECASE | re.VERBOSE,
)
MASKED = [
    v for k in ("GH_TOKEN", "POSTMARK_API_KEY", "NTFY_TOKEN") if (v := env(k))
]


def secret(text):
    return SECRET.search(text) or any(v in text for v in MASKED)


def clean(line):
    """One line of someone else's text, safe to show."""
    line = CONTROLS.sub("", ESCAPES.sub("", line.replace("\t", "  ")))
    if secret(line):
        # read_log goes by the margin
        margin = re.match(r"\s*([\w.+-]*> ?)?", line)[0]
        return ("" if secret(margin) else margin) + (
            "[left out: this line may hold a secret]")
    return re.sub(r"/nix/store/[a-z0-9]{32}-", "/nix/store/…-", line)


def cut(text, length):
    return text if len(text) <= length else text[: length - 1].rstrip() + "…"


def short(text):
    """Commits by their first seven digits."""
    return re.sub(r"\b([0-9a-f]{7})[0-9a-f]{33}\b", r"\1", text)


def join(words):
    words = list(words)
    return " and ".join(w for w in (", ".join(words[:-1]), words[-1]) if w)


# --- what a log says -----------------------------------------------------

URL_HOST = re.compile(r"https?://([^/\s'\":]+)")
NAMED_HOST = re.compile(
    r"(?:resolve host(?:name)?:? '?|connect to )([\w-]+(?:\.[\w-]+)+)"
)
LOCAL = re.compile(
    r"^(localhost|127\.|10\.|192\.168\.|[^.]+$)"
    r"|\.(test|local|localdomain|internal|invalid|example)$"
)
STATUS = re.compile(
    r"(?:returned error:|HTTP error|RPC failed; HTTP) (429|5\d\d)\b"
)
# a line has to match both patterns
NETWORK = [
    (r"Could not resolve host|Temporary failure in name resolution", "",
     "could not be resolved"),
    (r"Failed to connect to \S+ port|Couldn't connect to server", "",
     "could not be reached"),
    (r"timed out|Timeout was", r"curl|https?:|unable to access",
     "did not answer in time"),
    (r"RPC failed; curl (18|28|35|52|55|56|92)\b", "",
     "broke off the connection"),
    (r"reset by peer|SSL connect error", r"curl|https?:",
     "broke off the connection"),
]
# what a failed download says after its first complaint
AFTERMATH = re.compile(
    r"early EOF|expected flush|unpack-objects|index-pack|fetch-pack"
    r"|Unable to checkout|git fetch|hung up|RPC failed|curl: \("
    r"|^[✅☢]|^error:$|some errors|Tests failed"
)
CANNOT = re.compile(
    r"error: (?:Cannot build|builder for) "
    r"'(?:/nix/store/[^-']+-)?([^']+?)(?:\.drv)?'(?: failed with (.*?);?$)?"
)
LEAF = re.compile(r"(?:\s*error(?:\[\w+\])?: |##\[error\])(.+)")
DERIVED = re.compile(
    r"Cannot build|Build failed due|builder for|Tests failed|some errors"
    r"|Process completed"
)
FETCH = re.compile(r"Failed to fetch|unable to download|cannot download")
FAILED_TEST = re.compile(r"(❌|☢\ufe0f?)\s*(\S+)")
TELLING = re.compile(
    r"\b(error|fatal|fail(ed|ure|ures|s)?|panic|traceback|assert\w*|exception"
    r"|denied|refused|rejected|not found|cannot|unable|mismatch|no such)\b"
    r"|!!!|[❌☢✗✘]",
    re.I,
)


def network(lines):
    """What went wrong on the network according to these lines, or None when
    something else did, or did afterwards."""
    found = elsewhere = None
    for line in lines:
        status = STATUS.search(line)
        said = f"answered {status[1]}" if status else next(
            (words for one, two, words in NETWORK
             if re.search(one, line) and re.search(two, line)), None
        )
        host = URL_HOST.search(line) or NAMED_HOST.search(line)
        if host and LOCAL.search(host[1]):
            continue
        if FETCH.search(line) and host:
            elsewhere = host[1]
        if said and "retrying" not in line:
            rank = (host is not None, status is not None)
            if found is None or rank >= found[0]:
                found = rank, host and host[1], said
        elif found and TELLING.search(line) and not (
                AFTERMATH.search(line) or FETCH.search(line)):
            return None
    return found and f"{found[1] or elsewhere or 'a server'} {found[2]}"


def pick(lines):
    """The lines of a log to show, and whether any of them names an error."""
    lines = [line.rstrip() for line in lines
             if re.search(r"\w", line) and line.strip() != "error:"]
    telling = [line for line in lines if TELLING.search(line)]
    return list(dict.fromkeys(telling or lines))[-MAX_LINES:], bool(telling)


def failed_builds(lines):
    """The derivations whose own builder failed: {name: (reason, log)}."""
    found = {}
    for i, line in enumerate(lines):
        match = CANNOT.match(line)
        if not match:
            continue
        name, reason = match[1], match[2] or ""
        log = []
        for more in lines[i + 1:]:
            if more and not more.startswith(" "):
                break
            more = more.strip()
            if more.startswith("Reason: "):
                reason = more[8:].rstrip(".")
            elif more.startswith(">"):
                log.append(more[2:])
        if name in found or re.search(r"dependenc(y|ies) failed", reason):
            continue
        if not log:  # `nix build -L` prefixes each line with the name
            prefixed = (re.match(r"(\S+?)> (.*)", x) for x in lines[:i])
            log = [m[2] for m in prefixed if m and name.startswith(m[1])]
        found[name] = reason, log
    return found


def leaves(lines):
    """The errors that are not about another one, with where they are."""
    found = []
    for i, line in enumerate(lines):
        match = LEAF.match(line)
        if not match or DERIVED.match(match[1]):
            continue
        block = [match[1]]
        for more in lines[i + 1: i + 6]:
            if not more.startswith("  ") or LEAF.match(more):
                break
            block.append(more)
        if block not in found:
            found.append(block)
    return found


def read_log(text):
    """(cause, is it the network, [(heading, lines)]) of a step that failed."""
    lines = [
        clean(re.sub(r"^\ufeff?\d{4}-\d\d-\d\dT[\d:.]+Z ", "",
                     line[:MAX_WIDTH]))
        for line in re.split(r"\r?\n|\r", text[-MAX_READ:])
    ]
    # the steps after the one that failed, and those before it with its script
    for i, line in enumerate(lines):
        if line.startswith("##[error]Process completed"):
            lines = lines[:i]
            break
    for i in range(len(lines) - 1, -1, -1):
        if lines[i].startswith("##[endgroup]"):
            lines = lines[i + 1:]
            break

    causes, faults, parts = [], [], []

    for name, (reason, log) in failed_builds(lines).items():
        # a test is no download, whatever its own log says of networks, and
        # a build that finds no name may be one that has no network at all
        fault = None
        if not re.match(r"(vm-test-)?run-", name):
            fault = network(log)
        if fault and fault.endswith("resolved"):
            fault = None
        name = name.removeprefix("vm-test-run-")
        shown, telling = pick(log)
        heading = f"{name}: {reason or 'failed'}"
        if shown and not telling:
            heading += "; no line of its log names an error, it ends with"
        causes.append(fault or f"{name} failed")
        faults.append(fault)
        parts.append((heading, shown))
    errors = leaves(lines)
    for block in errors:
        if block[0].startswith("hash mismatch"):
            causes.insert(0, cut(block[0], 90))
            faults.append(None)
            parts.insert(0, ("", block))
    if causes:
        return "; ".join(dict.fromkeys(causes)), all(faults), parts

    # not what builds print, nor the trace of an error
    fault = network(
        line for line in lines
        if not re.match(r"\S+> ", line)
        and (not line.startswith("  ") or LEAF.match(line))
    )
    if errors and not all(network(b) or FETCH.match(b[0]) for b in errors):
        fault = None

    tests = {}
    for i, line in enumerate(lines):
        match = FAILED_TEST.match(line)
        if match:
            fault = fault if match[1] != "❌" else None
            until = next(
                (j for j, x in enumerate(lines[i + 1:], i + 1)
                 if not x.strip() or re.match(r"✅|❌|☢|error:", x)),
                len(lines),
            )
            tests[match[2]] = lines[i + 1: min(until, i + 7)]
    if tests:
        shown = list(tests)[:MAX_LINES]
        if len(tests) == 1:
            shown = next(iter(tests.values()))
        elif len(tests) == 2:
            shown = [x for name in tests for x in [name, *tests[name]]]
        elif len(tests) > len(shown):
            shown.append(f"and {len(tests) - len(shown)} more")
        count = f"{len(tests)} tests failed"
        if len(tests) == 1:
            count = f"{next(iter(tests))} failed"
        parts.append((count, shown))
    # an error of nix's evaluation has a trace, which is no help here
    if errors and not tests and "error:" not in lines:
        parts.append(("", pick(lines[-40:])[0]))
        errors, cause = [], errors[-1][0]
    for block in errors[-3:]:
        parts.append(("", block))
    if parts:
        if tests:
            cause = count
        elif errors:
            cause = errors[-1][0]
        return fault or cut(cause, 90), bool(fault), parts

    shown, telling = pick(lines)
    if telling:
        cause = re.sub(r"^(fatal|error): ", "", shown[-1].strip(),
                       flags=re.I)
        return fault or cut(cause, 90), bool(fault), [("", shown)]
    heading = "no line of its log names an error, it ends with"
    return None, False, [(heading, shown)] if shown else []


# --- the run -------------------------------------------------------------

def fetch(path):
    if time.monotonic() > DEADLINE:
        raise TimeoutError("out of time")
    request = urllib.request.Request(f"{api}/repos/{repo}/{path}")
    request.add_header("Accept", "application/vnd.github+json")
    # not sent on to where a log is redirected
    request.add_unredirected_header("Authorization",
                                    f"Bearer {env('GH_TOKEN')}")
    with urllib.request.urlopen(request, timeout=30) as answer:
        return answer.read(MAX_LOG).decode(errors="replace")


def warn(what, error):
    print(f"neusis-ci-mail: {what}: {error}", file=sys.stderr)


def link(url, fallback):
    return url if str(url).startswith(server + "/") else fallback


def the_name(job):
    # "gates / tests / T2 package checks", by the workflows it was called from
    return clean(job["name"].split(" / ")[-1])


def explain(entry, log):
    try:
        cause, fault, parts = read_log(log())
        entry.update(cause=cause, network=fault, parts=parts, read=True)
    except Exception as error:
        warn(f"the log of {entry['name']}", error)
        entry["parts"] = [("its log could not be read", [])]


def the_jobs(run, run_url):
    """The run's failed jobs, the names of the cancelled, and what to say
    when they cannot be read."""
    jobs = []
    note = None
    try:
        for page in range(1, 6):
            some = json.loads(fetch(
                f"actions/runs/{run}/jobs?per_page=100&page={page}"
            ))["jobs"]
            jobs += some
            if len(some) < 100:
                break
    except Exception as error:
        warn("the run's jobs", error)
        note = "The run's jobs could not be read; the run has them."

    failed, cancelled = [], []
    for job in sorted(jobs, key=lambda job: job["name"]):
        if job.get("conclusion") == "cancelled":
            cancelled.append(the_name(job))
        if job.get("conclusion") not in ("failure", "timed_out"):
            continue
        entry = {"name": the_name(job), "url": link(job["html_url"], run_url),
                 "cause": None, "network": False, "parts": [], "read": False}
        failed.append(entry)
        if len(failed) > MAX_JOBS:
            continue
        explain(entry, lambda: fetch(f"actions/jobs/{int(job['id'])}/logs"))
        step = next((s["name"] for s in job.get("steps") or []
                     if s.get("conclusion") == "failure"), None)
        if step and not entry["cause"]:
            entry["cause"] = f"failed at “{cut(clean(step), 60)}”"

    # the job that alerts, of which GitHub has no log yet
    if env("ALERT_LOG"):
        here = next((job for job in jobs if job.get("status") == "in_progress"
                     and job.get("runner_name") == env("RUNNER_NAME")),
                    {"name": "this job", "html_url": run_url})
        entry = {"name": the_name(here),
                 "url": link(here["html_url"], run_url),
                 "cause": None, "network": False, "parts": [], "read": False}
        log = pathlib.Path(env("ALERT_LOG"))
        explain(entry, lambda: log.read_text(errors="replace"))
        failed.insert(0, entry)
    for entry in failed:
        entry["parts"] = sized(entry["parts"])
    return failed, cancelled, note


def sized(parts):
    """An excerpt of a size a mail can have."""
    if len(parts) > MAX_PARTS:
        parts = [*parts[:MAX_PARTS],
                 (f"and {len(parts) - MAX_PARTS} more", [])]
    return [(cut(heading, MAX_LINE), [cut(x, MAX_LINE) for x in lines])
            for heading, lines in parts]


def the_commit(sha):
    if not re.fullmatch(r"[0-9a-f]{40}", sha or ""):
        return None
    subject = ""
    try:
        message = json.loads(fetch(f"commits/{sha}"))["commit"]["message"]
        subject = cut(clean(message.split("\n")[0]), 200)
    except Exception as error:
        warn(f"the commit {sha}", error)
    return sha[:7], f"{server}/{repo}/commit/{sha}", subject


def held(entry):
    """What a held group's entry in the report says, and what it means."""
    group = entry["group"]
    where = f"stays at {entry['from']}" if entry["from"] else (
        "has no commit yet")
    lead = short(clean(f"deploy/{group} {where}: {entry['reason']}."))
    effect = "The branch did not move, so it changed nothing on a machine."
    try:
        plan = json.loads(pathlib.Path(env("ALERT_PLAN")).read_text())
        hosts = [clean(m["host"]) for m in plan[group]["members"]]
        if hosts:
            follow = "follows" if len(hosts) == 1 else "follow"
            effect = (f"{join(hosts)} {follow} it. The branch did not move, "
                      "so it changed nothing there.")
    except Exception as error:
        warn("the hosts of the group", error)
    return lead, effect


def rerun(jobs, run):
    """What to say of the jobs that failed on the network."""
    faults = [job["name"] for job in jobs if job["network"]]
    others = [job["name"] for job in jobs if not job["network"]]
    known = [job["name"] for job in jobs if job["read"] and not job["network"]]
    if not faults:
        return None, None
    if others:
        looks = "looks" if len(faults) == 1 else "look"
        does = "does" if len(known) == 1 else "do"
        return (f"{join(faults)} {looks} like a network fault, which a re-run "
                "may fix." + (f" {join(known)} {does} not." if known else "")
                ), None
    return ("This looks like a network fault, which a re-run may fix:",
            f"gh run rerun {run} --failed -R {repo}")


# --- the mail ------------------------------------------------------------

STYLE = """
@media (prefers-color-scheme: dark) {
  body, .page { background: #16181c !important; color: #e6e6e6 !important; }
  .soft { color: #a3a8b0 !important; }
  .rule { border-color: #363a42 !important; }
  .log { background: #22252b !important; color: #e6e6e6 !important; }
  a { color: #8ab4f8 !important; }
}
"""
FONT = ("font-family:-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,"
        "Helvetica,Arial,sans-serif;font-size:16px;line-height:1.5;")
MONO = "font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;"
LOG = (MONO + "font-size:13px;line-height:1.45;white-space:pre-wrap;"
       "overflow-wrap:anywhere;word-break:break-word;background:#f3f4f6;"
       "color:#1f2328;padding:10px 12px;border-radius:6px;margin:8px 0 0;")
SOFT = "color:#5b626b;"


def as_html(mail):
    e = html.escape

    def a(url, text):
        return f'<a href="{e(url)}" style="color:#0b57d0;">{e(text)}</a>'

    def p(inner, style="", kind=""):
        return (f'<p class="{kind}" style="margin:0 0 12px;{style}">'
                f'{inner}</p>')

    out = [p(e(mail["repo"]), SOFT + "font-size:14px;margin:0;", "soft"),
           f'<h1 style="font-size:20px;line-height:1.3;margin:0 0 12px;">'
           f'{e(mail["headline"])}</h1>']
    out += [p(e(text)) for text in mail["said"]]
    if mail["rerun"]:
        out.append(p(e(mail["rerun"])))
    if mail["command"]:
        out.append(f'<pre class="log" style="{LOG}margin:0 0 12px;">'
                   f'{e(mail["command"])}</pre>')
    for job in mail["jobs"]:
        out.append('<div class="rule" style="border-top:1px solid #d8dce1;'
                   'padding:14px 0;">')
        out.append('<div style="font-weight:600;">'
                   f'{a(job["url"], job["name"])}</div>')
        if job["cause"]:
            out.append(f'<div>{e(job["cause"])}</div>')
        for heading, lines in job["parts"]:
            if heading and heading != job["cause"]:
                out.append(f'<div class="soft" style="{SOFT}font-size:14px;'
                           f'margin-top:8px;">{e(heading)}</div>')
            if lines:
                text = e("\n".join(lines))
                out.append(f'<pre class="log" style="{LOG}">{text}</pre>')
        out.append("</div>")
    out.append('<div class="rule" style="border-top:1px solid #d8dce1;'
               'padding-top:14px;">')
    out += [p(e(text), SOFT + "font-size:14px;", "soft")
            for text in mail["notes"]]
    if mail["commit"]:
        sha, url, subject = mail["commit"]
        out.append(p(f"{a(url, sha)} {e(subject)}"))
    out.append(p(" &middot; ".join(a(u, t) for t, u in mail["links"])))
    out.append("</div>")
    body = "\n".join(out)
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<meta name="supported-color-schemes" content="light dark">
<title>{e(mail["subject"])}</title>
<style>{STYLE}</style>
</head>
<body style="margin:0;padding:0;background:#ffffff;color:#1f2328;">
<div class="page" style="max-width:640px;margin:0 auto;padding:20px 16px;\
{FONT}background:#ffffff;color:#1f2328;">
{body}
</div>
</body>
</html>
"""


def as_text(mail):
    out = [f'{mail["repo"]}: {mail["headline"]}', "", *mail["said"]]
    if mail["rerun"]:
        out += ["", mail["rerun"]]
    if mail["command"]:
        out += [f'  {mail["command"]}']
    for job in mail["jobs"]:
        cause = f': {job["cause"]}' if job["cause"] else ""
        out += ["", f'* {job["name"]}{cause}', f'  {job["url"]}']
        for heading, lines in job["parts"]:
            if heading and heading != job["cause"]:
                out.append(f"  {heading}")
            out += [f"    {line}" for line in lines]
    out += ["", *mail["notes"]]
    if mail["commit"]:
        sha, url, subject = mail["commit"]
        out += [f"Commit {sha} {subject}".rstrip(), f"  {url}"]
    out += [f"{text}: {url}" for text, url in mail["links"]]
    return "\n".join(out) + "\n"


def main():
    args = argparse.ArgumentParser(prog="neusis-ci-mail")
    for name in ("--title", "--message", "--out"):
        args.add_argument(name, required=True)
    args.add_argument("--details", default="")
    args = args.parse_args()

    run = env("GITHUB_RUN_ID") or ""
    run_url = f"{server}/{repo}/actions/runs/{run}"
    title = args.title.removeprefix("auto-update: ")
    headline = title.removesuffix(": the failure changed")

    entry = json.loads(env("ALERT_HELD") or "null")
    if entry:
        lead, effect = held(entry)
        commit = entry.get("to")
        cause = [short(clean(entry["reason"]))]
    else:
        # the links are at the end of the mail
        lead = re.sub(r"\s*" + re.escape(run_url), "", clean(args.message))
        lead = re.sub(r":$", ".", lead)
        effect, commit = env("ALERT_EFFECT"), env("ALERT_COMMIT")
        cause = []
    said = [text for text in (lead, effect) if text]
    if headline != title:
        said.insert(0, "It fails in another way than when the last mail came.")

    jobs, cancelled, note = [], [], None
    # a group is also held for its commit, which no failed job explains
    if env("ALERT_JOBS") and (not entry or re.search(
            r"tests failed|did not build", entry["reason"])):
        jobs, cancelled, note = the_jobs(run, run_url)
    details = [clean(line) for line in args.details.splitlines()]
    if details and not jobs:
        jobs = [{
            "name": "What failed", "url": run_url,
            "cause": None, "network": False, "read": False,
            "parts": sized([("", details[:40])]),
        }]
    notes = [note] if note else []
    if cancelled:
        notes.append(f"Cancelled before the end: {join(cancelled)}.")
    looks, command = rerun(jobs, run)

    causes = list(dict.fromkeys(j["cause"] for j in jobs if j["cause"]))
    if len(causes) > 2:
        causes = [causes[0], f"and {len(causes) - 1} more"]
    cause = "; ".join(cut(c, 70) for c in causes or cause)
    name = repo.split("/")[-1]
    links = [("The run", run_url)]
    issue = env("ALERT_ISSUE") or ""
    if issue.startswith(server + "/"):
        links.append((f"Issue #{issue.split('/')[-1]}", issue))
    subject = f"[{name}] {headline}" + (f": {cause}" if cause else "")
    mail = {
        "repo": name, "headline": headline, "said": said, "rerun": looks,
        "command": command, "jobs": jobs, "notes": notes, "links": links,
        "commit": the_commit(commit),
        "subject": cut(re.sub(r"\s+", " ", clean(subject)), 160),
    }

    out = pathlib.Path(args.out)
    for part, text in (("subject", mail["subject"]), ("text", as_text(mail)),
                       ("html", as_html(mail))):
        (out / part).write_text(text, encoding="utf-8")


if __name__ == "__main__":
    main()
