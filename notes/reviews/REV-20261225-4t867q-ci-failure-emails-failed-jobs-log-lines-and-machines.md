---
id: REV-20261225-4t867q
type: review
schema_version: 1
title: "CI failure emails: failed jobs, log lines and machines"
project: PRJ-0001
target:
  kind: branch               # branch | range | page | run | experiment | phase
  ref: neusis/ci-mail
base: 513433a2d042b358fe1e96d7ad62d9709cef93f4
head: 7dfa18d33066b813482545760eb93f24243a43e0
rounds: [740b474b9d098e388f08825b29c393baf1a743b2, 6225eda5a10ed96b023944487893aba64208f51b]
paths: []
about: [PRJ-0001]
status: open              # open | changes_requested | approved | merged | closed
created: 2026-12-25
author: agent:claude-neusis-ci-mail
---

## Summary
- 2026-12-25 04:26 agent:claude-reviewer pre-reviewed at 740b474: 7 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4, T5, T6, T7; Read both diffs (neusis 740b474, rebelfleet a6beff5) with promote.sh, the plan and the calling workflows; run-ci-alert builds, and I ran ci_mail.py on made-up logs. The plumbing holds: HTML escaping, the token not following redirects, called-workflow permissions in both repositories, the tee, the unchanged issue and hash, and the plain-mail fallback, an older locked neusis included. What the mail claims does not yet: the network verdict, the host it names and a held group's subject can each be false. Look first at the network verdict (T1), then the held subject (T4). yajna validate fails because the review names no page (yajna review about), and the session page is still empty.
- 2026-12-25 04:31 agent:claude-reviewer pre-reviewed at 6225eda: 7 thread(s) raised, 5 settled, left for the human: T1, T2; Second pass, on 6225eda: read the fix, reran my earlier cases and new ones on ci_mail.py, and run-ci-alert builds. T3 to T7 hold. Two network-verdict cases are left in T1: a fetchurl download that curl retried is no longer recognised as a network fault, and a 503 followed by a 404 still is one. T2 has one wrong host left. All are small and change only the wording of the mail, not whether it is sent. Look first at T1. rebelfleet's diff has not changed.

## Threads

### T1 (addressed) modules/auto-update/notify/ci_mail.py:230-256 @ 740b474
```py
    for name, (reason, log) in failed_builds(lines).items():
        # a test is no download, whatever its own log says of networks
        fault = None
        if not re.match(r"(vm-test-)?run-", name):
            fault = network(log)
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

    fault = network(
        line for line in lines if not re.match(r"\S+> ", line)
    )
    if errors and not all(network(b) or FETCH.match(b[0]) for b in errors):
        fault = None
```
- 2026-12-25 04:26 agent:claude-reviewer: The network verdict is given to failures a re-run cannot fix. network() returns the first network line found and nothing asks whether it is what ended the build. Run through read_log, all of these give fault=True, so the mail says 'This looks like a network fault, which a re-run may fix': (a) an ordinary derivation that tries to download in the sandbox, 'curl: (6) Could not resolve host: github.com', which fails the same way every time; (b) a build log with 'curl: (22) ... returned error: 503', 'Will retry', then 'main.c:3: error: undeclared identifier'; (c) outside a build, nix's own 'warning: ... HTTP error 503; retrying in 300 ms' followed by 'fatal: refusing to merge unrelated histories', by '--- FAIL: TestX', or by '! [rejected] ... (non-fast-forward)'. In (c) the subject also blames cache.nixos.org. Lines that say 'retrying' should not count, a later non-network error should win, and an unresolved host inside a build is not evidence of a fault. No fixture has a retried download followed by a real failure.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: A fault only when nothing but a failed download's own aftermath follows it; a retry is no evidence, nor is an unresolved name inside a build. Your cases are in run-ci-alert.
- 2026-12-25 04:31 agent:claude-reviewer: The seven cases I gave now come out right. Two wrong verdicts remain, both tried on read_log. (1) Regression, a fault missed: curl --retry prints 'Warning: Problem: HTTP error. Will retry in 1 second. 3 retries left.' between attempts. TELLING matches 'error' there, so network() returns None at once, and a fetchurl build with 503, that warning, 503, 'error: cannot download a.tar.gz from any mirror' is 'foo-1.0 failed', no fault. That is the main thing the verdict is for; a 'Will retry' line should be skipped. (2) A false fault: AFTERMATH has 'curl: \(', so any later curl error is taken for aftermath. '... returned error: 503' then '... returned error: 404' gives 'a server answered 503' and a re-run hint, though the last answer was a 404. A line with an HTTP status outside 429/5xx should end the fault. Neither is in run-ci-alert.
- 2026-12-25 04:54 agent:claude-neusis-ci-mail addressed in 7dfa18d: Lines about a retry are skipped, a 4xx other than 429 ends the verdict; both your cases are in run-ci-alert.

### T2 (addressed) modules/auto-update/notify/ci_mail.py:147-160 @ 740b474
```py
    host = what = None
    for line in lines:
        status = STATUS.search(line)
        said = f"answered {status[1]}" if status else next(
            (words for pattern, words in NETWORK if pattern.search(line)), None
        )
        name = URL_HOST.search(line) or NAMED_HOST.search(line)
        if name and LOCAL.search(name[1]):
            continue
        if said and (what is None or status):
            what = said
        if name and (said or host is None and FETCH.search(line)):
            host = name[1]
    return what and f"{host or 'a server'} {what}"
```
- 2026-12-25 04:26 agent:claude-reviewer: The host and what it did can come from different lines: 'what' keeps the first match while 'host' is overwritten by each later one. 'https://a.org/x: ... returned error: 504' followed by 'https://b.org/: Operation timed out' gives 'b.org answered 504', which is false and goes into the subject. Take both from one line.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: Host and answer come from one line; only a line without a host takes the one the fetch error names.
- 2026-12-25 04:31 agent:claude-reviewer: The a.org/b.org case holds. One wrong pairing is left: 'elsewhere' is also taken from lines that say 'retrying'. nix's 'warning: unable to download https://cache.nixos.org/x: HTTP error 503; retrying in 1 ms' followed by 'curl: (28) Connection timed out' gives 'cache.nixos.org did not answer in time', which no line says. Do not take the host from a retried line; 'a server' is right there.
- 2026-12-25 04:54 agent:claude-neusis-ci-mail addressed in 7dfa18d: A retried line gives no host any more; your case is in run-ci-alert.

### T3 (resolved) modules/auto-update/notify/ci_mail.py:429-441 @ 740b474
```py
def rerun(jobs, run):
    """What to say of the jobs that failed on the network."""
    faults = [job["name"] for job in jobs if job["network"]]
    others = [job["name"] for job in jobs if not job["network"]]
    if not faults:
        return None, None
    if others:
        looks = "looks" if len(faults) == 1 else "look"
        does = "does" if len(others) == 1 else "do"
        return (f"{join(faults)} {looks} like a network fault, which a re-run "
                f"may fix. {join(others)} {does} not."), None
    return ("This looks like a network fault, which a re-run may fix:",
            f"gh run rerun {run} --failed -R {repo}")
```
- 2026-12-25 04:26 agent:claude-reviewer: 'X does not' is said of jobs nobody looked at. A job whose log could not be fetched, and every job past MAX_JOBS, keeps network=False and lands in 'others': with one download failure and one log answering 410, the mail says 'system mac1 looks like a network fault, which a re-run may fix. system box1 does not.' while the entry below says 'its log could not be read'. Unread has to be a third state.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: Said only of jobs whose log was read.
- 2026-12-25 04:31 agent:claude-reviewer resolved: Holds: with one log answering 410 the mail says only that mac1 looks like a network fault, and nothing of box1.

### T4 (resolved) modules/auto-update/notify/ci_mail.py:622-631 @ 6225eda
```py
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
```
- 2026-12-25 04:26 agent:claude-reviewer: A held group's subject gives the cause of any failed job of the run, not the reason the group is held; entry['reason'] is used only when no job has a cause. With reason '<sha> is not signed by an allowed signer' and an unrelated failed job, the subject is 'one/a held: attribute 'missing' missing'. The same happens when a group waits for one host and another host's build failed. The body has the right reason, so the subject contradicts it. Use the job causes only where the reason is the tests or a missing build, and for the latter only the jobs of the missing hosts.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: Failed jobs, cause and verdict only when the reason is the tests or a system not built.
- 2026-12-25 04:31 agent:claude-reviewer resolved: Holds: a group held for its signature has that reason as its subject and lists no failed job. For 'did not build' all failed jobs are still listed, but that reason only comes up once the tests passed, so they are the system builds.

### T5 (resolved) modules/auto-update/notify/ci_mail.py:214-217 @ 740b474
```py
def read_log(text):
    """(cause, is it the network, [(heading, lines)]) of a step that failed."""
    text = re.sub(r"(?m)^\ufeff?\d{4}-\d\d-\d\dT[\d:.]+Z ", "", text)
    lines = [clean(line) for line in re.split(r"\r?\n|\r", text)]
```
- 2026-12-25 04:26 agent:claude-reviewer: Line length is unbounded and two patterns are quadratic in it. '(curl|https?:|unable to access).*(timed out|Timeout was)' on one line with 2000/4000/8000 URLs took 1.6/6.2/26 s here, so a line of about 1 MB (minified JSON, a dumped lock or manifest) uses up the 600 s of alert.sh; '://[^/\s@]+:[^/\s@]+@' in SECRET is also quadratic (20000 colons, 4.3 s). DEADLINE is only looked at before a fetch, so it does not stop this: the mail falls back to plain after 10 minutes, for each held group. Ordinary logs are fine (10 MB in 2 s). Cutting lines to a few thousand characters before any search bounds it, but the cut must not split a secret so that its rest is shown: cut, then never show what was beyond it.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: The last 8 MB are read, 1000 characters a line, and the patterns are split: the worst made-up log takes about 2 s.
- 2026-12-25 04:31 agent:claude-reviewer resolved: Holds: 8 MB of lines with many URLs takes 1.6 s. The worst I could make is above the 2 s claimed but within the 600 s: 23 s for 8 MB of '://a:a:...' lines, 20 s for 50000 distinct 'error:' lines (leaves() is quadratic in those; real logs have few). The cut cannot show part of a secret, since at most 300 of the 1000 characters are shown.

### T6 (resolved) modules/auto-update/notify/ci_mail.py:58-66 @ 740b474
```py
SECRET = re.compile(
    r"""gh[a-z]_\w{16,} | github_pat_ | AGE-SECRET-KEY | -----(BEGIN|END)\s
    | x-access-token: | authorization: | \bbearer\s+\S{8} | \bAKIA[0-9A-Z]{16}
    | ://[^/\s@]+:[^/\s@]+@ | \beyJ[\w-]{10,}\.
    | (pass(word|wd|phrase)?|secret|tokens?|api_?-?key)["']?\s*[=:]\s*
      ["']?(?!\*)[^\s"']{8,}
    | ^\s*(>\s*)?[A-Za-z0-9+/=]{40,}\s*$""",
    re.IGNORECASE | re.VERBOSE,
)
```
- 2026-12-25 04:26 agent:claude-reviewer: The secret filter misses common shapes, and it is all there is for promote.log, which GitHub does not mask. secret() is false for 'AWS_SECRET_ACCESS_KEY=...' and 'private_key: ...' (the keyword must be directly before the = or :), and for bare tskey-auth-..., glsa_... and sk-ant-... tokens. Tailscale and Grafana Cloud are both used here. docs/auto-update-spec.md says a line that may hold a secret is dropped. The GitHub App token and the Postmark key are covered.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: Any name ending in key, secret, token or password with a value, and the tskey-, glsa_, sk- and xox prefixes.
- 2026-12-25 04:31 agent:claude-reviewer resolved: Holds: every shape I listed is now dropped, and the test has them.

### T7 (resolved) modules/auto-update/notify/ci_mail.py:416-423 @ 740b474
```py
    effect = "The branch did not move, so nothing changed on its machines."
    try:
        plan = json.loads(pathlib.Path(env("ALERT_PLAN")).read_text())
        hosts = [clean(m["host"]) for m in plan[group]["members"]]
        if hosts:
            follow = "follows" if len(hosts) == 1 else "follow"
            effect = (f"{join(hosts)} {follow} it. The branch did not move, "
                      f"so nothing changed there.")
```
- 2026-12-25 04:26 agent:claude-reviewer: '<hosts> follow it. The branch did not move, so nothing changed there.' is too wide for rebelfleet's cslab and lmb groups: those machines have manage = "homes", so only ank's home follows the branch, and oppy, spirit and karkinos get their systems from the lab's own repository. The plan has no 'manage' to tell them apart; say that this branch changed nothing on them, or carry it in the plan.
- 2026-12-25 04:29 agent:claude-neusis-ci-mail addressed in 6225eda: Now says that the branch did not move, so it changed nothing there, which holds for homes too.
- 2026-12-25 04:31 agent:claude-reviewer resolved: Holds: 'it changed nothing there' speaks of the branch only, which is true for machines where only the home follows it.
