"""Reference pages for `neusis.neusis.lib.<group>.<fn>`."""

from __future__ import annotations

import re
from collections import defaultdict

from . import md, modules, nixsrc
from .context import Context, Entry


_DEF = re.compile(r"^(\s*)flake\.neusis\.lib\.(\w+)(?:\.(\w+)[\w.]*)? =")


def _positions(ctx: Context) -> dict[str, dict[str, tuple[str, int]]]:
    """{group: {function: (file, line)}}, from every file that writes to
    `flake.neusis.lib`: a whole group, or one function of it."""
    found: dict[str, dict[str, tuple[str, int]]] = defaultdict(dict)
    for path in sorted((ctx.neusis / "modules").rglob("*.nix")):
        rel = path.relative_to(ctx.neusis).as_posix()
        lines = path.read_text().splitlines()
        at = {}  # first `name =` line in the file, for `inherit name;`
        for no, line in enumerate(lines, start=1):
            if m := re.match(r"\s+(\w+) =", line):
                at.setdefault(m[1], no)
        for start, line in enumerate(lines, start=1):
            m = _DEF.match(line)
            if not m:
                continue
            indent, group, name = m.groups()
            if name:
                found[group][name] = (rel, start)
                continue
            for no, inner in enumerate(lines[start:], start=start + 1):
                if inner == f"{indent}}};":
                    break
                if d := re.match(rf"{indent}  (\w+)(?:\.\w+)* =", inner):
                    found[group][d[1]] = (rel, no)
                elif d := re.match(rf"{indent}  inherit ([\w ]+);", inner):
                    found[group].update({n: (rel, at.get(n, no)) for n in d[1].split()})
    return found


def _available_as(ctx: Context, group: str, files: set[str]) -> str:
    """Where a consumer finds a group: its own flake has the ones a
    flakeModule defines there, neusis's has them all."""
    for name, mod in modules.flake_module_files(ctx).items():
        if files & set(mod["files"]):
            return (
                f"Available as `self.neusis.lib.{group}` in a flake that imports "
                f"`neusis.flakeModules.{name}`."
            )
    return f"Available as `inputs.neusis.neusis.lib.{group}`."


def lib(ctx: Context) -> list[Entry]:
    groups = ctx.meta["lib"]
    positions = _positions(ctx)
    entries = []
    for group in sorted(groups):
        fns = groups[group]
        lines = [
            f"# lib.{group}",
            "",
            _available_as(ctx, group, {file for file, _ in positions[group].values()}),
        ]
        page = f"reference/lib/{group}.md"
        for prefix in ("", "neusis.", "self.neusis.", "inputs.neusis.neusis.", "flake.neusis."):
            ctx.symbol(f"{prefix}lib.{group}", page)
        for name in sorted(fns):
            fn = fns[name]
            target = f"{page}#{name}"
            # Bare names only when they read as a function name (camelCase),
            # not a common word like `icons`.
            if re.search(r"[a-z][A-Z]", name):
                ctx.symbol(name, target)
            for prefix in (
                "",
                "lib.",
                "neusis.lib.",
                "self.neusis.lib.",
                "inputs.neusis.neusis.lib.",
                "flake.neusis.lib.",
            ):
                ctx.symbol(f"{prefix}{group}.{name}", target)
            lines += ["", f"## `{name}` {{#{name}}}", ""]
            file, line_no = positions[group][name]
            src = ctx.read_source(file)
            doc = nixsrc.comment_above(src, line_no)
            lines += [md.prose(doc) or "*No description in source.*", ""]

            if fn["type"] == "lambda":
                named, positional = nixsrc.function_args(src, line_no)
                if fn["args"]:
                    # The names and what is optional come from evaluation; the
                    # source adds the order, defaults and comments.
                    parsed = {a["name"]: a for a in named if a["name"] in fn["args"]}
                    rows = []
                    for arg in [*parsed, *(n for n in fn["args"] if n not in parsed)]:
                        a = parsed.get(arg, {"default": None, "doc": ""})
                        default = md.inline(a["default"]) if a["default"] else "*optional*"
                        rows.append([md.inline(arg), default if fn["args"][arg] else "*required*", a["doc"]])
                    lines += [md.table(["Argument", "Default", "Notes"], rows), ""]
                elif positional:
                    lines += [md.code(f"{name} " + " ".join(positional)), ""]
            else:
                lines += [f"*Value of type `{fn['type']}`.*", ""]

            lines += [f"Defined in {ctx.source_link(file, line_no)}."]
        ctx.write(page, "\n".join(lines))
        entries.append(Entry(group, page))

    rows = [[f"[`{g}`]({g}.md)", ", ".join(f"`{f}`" for f in sorted(groups[g]))] for g in sorted(groups)]
    ctx.write(
        "reference/lib/index.md",
        "\n".join(
            [
                "# Library functions",
                "",
                "Plain Nix functions under the `neusis.lib` namespace. "
                "`labs` and `access` answer questions about the declared data, "
                "`modules` lists what a machine or a home is made of, and `build` "
                "evaluates it.",
                "",
                md.table(["Group", "Functions"], rows),
            ]
        ),
    )
    return entries
