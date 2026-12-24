"""The table: each value of the lab's oppy and of the example with its site data."""
import json, re, sys

lab, ours = (json.load(open(f))["values"] for f in sys.argv[1:3])


def redact(text):
    text = re.sub(r"/dev/disk/by-id/[^\"\s]+", "<disk>", text)
    text = re.sub(r"\b(?:[0-9a-f]{2}:){5,}[0-9a-f]{2}\b", "<mac>", text)
    text = re.sub(r"\b\d{1,3}(?:\.\d{1,3}){3}(?:/\d+)?\b", "<address>", text)
    # the lab's people and their ids
    text = re.sub(r"home-manager-\w+", "home-manager-<user>", text)
    text = re.sub(r"\buser-\d+", "user-<uid>", text)
    text = re.sub(r"\bibp\w+", "<cable>", text)
    return text


def norm(v):
    if isinstance(v, str):
        return "\n".join(sorted(" ".join(l.split()) for l in v.splitlines() if l.strip()))
    return v


def show(v):
    if isinstance(v, dict) and isinstance(v.get("only here"), list):
        v = {"only here": sorted({redact(x) for x in v["only here"]})}
    return redact(json.dumps(norm(v), sort_keys=True, ensure_ascii=False)).replace("|", "\\|")


equal, differ = [], []
for key in sorted(lab.keys() | ours.keys()):
    a, b = norm(lab.get(key)), norm(ours.get(key))
    if a == b:
        equal.append(key)
        continue
    if isinstance(a, dict) and isinstance(b, dict):
        keys = [k for k in a.keys() | b.keys() if a.get(k) != b.get(k)]
        a, b = ({k: d[k] for k in keys if k in d} for d in (a, b))
    elif isinstance(a, list) and isinstance(b, list) and all(isinstance(x, str) for x in a + b):
        a, b = {"only here": [x for x in a if x not in b]}, {"only here": [x for x in b if x not in a]}
    differ.append((key, a, b))

print(f"{len(equal)} of {len(equal) + len(differ)} values equal:\n")
print("\n".join(f"- {k}" for k in equal))
print("\n| Differs | the lab's oppy | the example with its site data |\n|---|---|---|")
for key, a, b in differ:
    print(f"| {key} | `{show(a)}` | `{show(b)}` |")
