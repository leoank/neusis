"""The test groups a change can reach, for `neusis test --changed`.

    neusis-test-select BASE

Prints `<group>\t<reason>` for each, from the files that differ between BASE's
merge base with HEAD and the working tree, untracked ones included. A case is a
value and has no derivation to compare, so the choice is by location and may
miss a dependency that no file mentions: it is for the loop while working, and
CI runs everything.

  a test file             its group
  modules/<capability>/   the capability's groups, and those of every directory
                          with a file that mentions it:
                          `<class>Modules.<capability>`, or an option under
                          `neusis.<capability>`; where that is a lab's or a
                          user's without tests, those of all labs and users
  labs, users, fleet/     every group of a lab or a user, whose tests evaluate
                          whole machines and homes
  core/, testing/, flake/, the lock, or a file no rule knows
                          everything
  prose, CI, examples     nothing
  always                  the rules every module keeps
"""
import re
import subprocess
import sys

SUFFIX = ".test.nix"
EVERYTHING = {"core", "testing", "flake"}
FLEET = {"labs", "users"}
ALWAYS = ["core/default-sets", "core/rules", "neusis-modules"]
# read by no test
IGNORED = re.compile(
    r"^(docs|notes|examples|scripts|old_modules|infra)/"
    r"|^\.(github|claude|yajna)/|\.md$"
    r"|^(LICENSE|\.envrc|\.gitignore|\.gitattributes|yajna\.toml)$"
)


def git(*args):
    out = subprocess.run(["git", *args], check=True, capture_output=True)
    return [f for f in out.stdout.decode().split("\0") if f]


def split(path):
    """modules/tailscale/admin.nix -> ("modules", "tailscale/admin.nix")"""
    root, _, rest = path.partition("/")
    return root, rest


def group_of(path):
    """The harness's rule (_harness.nix, groupOf)."""
    group = split(path)[1][: -len(SUFFIX)]
    return "./" + group if group.startswith("test") else group


def select(changed, files, read):
    """{ group: reason } for the changed paths, given all files."""
    tests = {f: group_of(f) for f in files if f.endswith(SUFFIX)}
    chosen = {}

    def add(groups, reason):
        for g in groups:
            chosen.setdefault(g, reason)

    def under(directory):
        """The groups of a directory, given without its root."""
        return [g for f, g in tests.items()
                if split(f)[1].startswith(directory + "/")]

    def fleet():
        return [g for f, g in tests.items()
                if split(f)[0] == "fleet" or g.split("/")[0] in FLEET]

    capabilities = {}
    for path in sorted(changed):
        root, rest = split(path)
        top = rest.split("/")[0]
        if path.endswith(SUFFIX):
            if path in tests:
                add([tests[path]], f"{path} changed")
        elif IGNORED.search(path) and root not in ("modules", "fleet"):
            continue
        elif root == "cli":
            add(under("cli"), f"{path} changed")
        elif root == "fleet" or (root == "modules" and top in FLEET):
            add(fleet(), f"{path} is a lab's or a user's")
        elif root == "modules" and "/" in rest and top not in EVERYTHING:
            capabilities.setdefault(top, path)
        else:
            add(list(tests.values()) + ["neusis-modules"],
                f"{path} reaches everything")

    for name, path in capabilities.items():
        add(under(name), f"{path} changed")
        word = re.escape(name)
        mention = re.compile(
            rf"(\w+Modules|neusis)\.{word}(?![\w-])"
        )
        for f in files:
            root, rest = split(f)
            if root not in ("modules", "fleet") or not f.endswith(".nix"):
                continue
            directory = rest.rpartition("/")[0]
            if directory.split("/")[0] == name or not directory:
                continue
            if mention.search(read(f)):
                groups = under(directory)
                # a user's bundle has no test beside it: machines' tests do
                if not groups and (root == "fleet"
                                   or directory.split("/")[0] in FLEET):
                    groups = fleet()
                add(groups, f"{f} mentions {name}")

    if chosen:
        known = set(tests.values()) | {"neusis-modules"}
        add([g for g in ALWAYS if g in known], "always")
    return chosen


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: neusis-test-select BASE")
    base = subprocess.run(["git", "merge-base", sys.argv[1], "HEAD"],
                          capture_output=True, text=True)
    if base.returncode:
        sys.exit(f"neusis test: no common commit with {sys.argv[1]}")
    top = git("rev-parse", "--show-toplevel")[0].strip()

    def ls(*args):
        return git("-C", top, *args)

    untracked = ls("ls-files", "-z", "--others", "--exclude-standard")
    changed = ls("diff", "--name-only", "--no-renames", "-z",
                 base.stdout.strip()) + untracked
    deleted = set(ls("ls-files", "-z", "--deleted"))
    files = [f for f in ls("ls-files", "-z") + untracked if f not in deleted]

    def read(path):
        with open(f"{top}/{path}", encoding="utf-8", errors="replace") as f:
            return f.read()

    for group, reason in sorted(select(set(changed), files, read).items()):
        print(f"{group}\t{reason}")


if __name__ == "__main__":
    main()
