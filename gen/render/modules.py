"""Reference pages for everything neusis exports as a module:
home-manager modules, system (NixOS/nix-darwin) modules, flakeModules,
and the `flake.neusis.*` schema."""

from __future__ import annotations

import posixpath
import re
from collections import defaultdict
from pathlib import PurePosixPath

from . import md, nixsrc
from .context import Context, Entry

# Module outputs, the one for both platforms first: it holds a module's
# general part, and the others what one platform adds.
_SYSTEM_KINDS = ["systemModules", "nixosModules", "darwinModules"]

_DEF = re.compile(
    r"^\s*flake\.(?P<kind>homeModules|systemModules|nixosModules|darwinModules)"
    r"\.(?P<name>[\w-]+)(\.imports)?\s*=",
    re.M,
)
FLAKE_MODULES = "modules/core/flakeModules.nix"
_NOT_IN_DEFAULT = re.compile(r"^\s*flake\.(\w+)\.default = allBut \[([^\]]*)\]", re.M)


def discover(ctx: Context, kinds: list[str]) -> dict[str, list[dict]]:
    """Find the module definitions of the given outputs in the source tree.

    Returns {name: [{kind, file, line, header}]}, a module's main file
    first: the one named after it, else one for both platforms, else one
    with a header comment. Files and directories prefixed `_` are skipped,
    as import-tree does, and so are tests and the `default` sets.
    """
    found: dict[str, list[dict]] = defaultdict(list)
    for path in sorted((ctx.neusis / "modules").rglob("*.nix")):
        rel = path.relative_to(ctx.neusis)
        if any(part.startswith("_") for part in rel.parts) or path.name.endswith((".test.nix", ".vm.nix")):
            continue
        text = path.read_text()
        for m in _DEF.finditer(text):
            if m["kind"] in kinds and m["name"] != "default":
                found[m["name"]].append(
                    {
                        "kind": m["kind"],
                        "file": rel.as_posix(),
                        "line": text.count("\n", 0, m.start("kind")) + 1,
                        "header": nixsrc.header_comment(text.splitlines()),
                    }
                )
    for name, files in found.items():
        files.sort(key=lambda f: (PurePosixPath(f["file"]).stem != name, kinds.index(f["kind"]), not f["header"]))
    return found


def _imported_by_name(ctx: Context) -> set[str]:
    """Modules the `default` sets leave out, so a user imports them."""
    text = "\n".join(ctx.read_source("modules/core/default-sets.nix"))
    return {name for _, names in _NOT_IN_DEFAULT.findall(text) for name in re.findall(r'"([\w-]+)"', names)}


def _options_by_module(options: dict, kinds: list[str]) -> dict[str, dict]:
    grouped: dict[str, dict] = defaultdict(dict)
    for name, opt in options.items():
        _, kind, module = (opt.get("neusisModule") or "..").split(".", 2)
        if kind in kinds:
            grouped[module][name] = opt
    return grouped


def _tutorial_link(ctx: Context, name: str, page: str) -> str | None:
    target = f"upstream/{name}/tutorial.md"
    if target not in ctx.nav_paths:
        return None
    depth = page.count("/")
    return "../" * depth + target


# How a module output is written in code: `homeModules.x`, `self.homeModules.x`,
# `inputs.neusis.homeModules.x`, …
_OUTPUT_PREFIXES = ("", "neusis.", "inputs.neusis.", "self.", "outputs.", "flake.")


def _module_symbols(ctx: Context, kinds: list[str], name: str, page: str) -> None:
    for kind in kinds:
        for prefix in _OUTPUT_PREFIXES:
            ctx.symbol(f"{prefix}{kind}.{name}", page)
    # A bare module name only when it can't be mistaken for the program it
    # configures (`supercharged-git` yes, `tailscale` no).
    if "-" in name:
        ctx.symbol(name, page)


def _usage(name: str, opts: dict, by_name: bool, where: str, outputs: list[str]) -> list[str]:
    """How to turn a module on: its own `enable`, or those of its parts."""
    enables = sorted(o for o in opts if o.endswith(".enable"))
    own = f"neusis.{name}.enable"
    if own in enables:
        enables = [own]
    else:
        depth = min((o.count(".") for o in enables), default=0)
        enables = [o for o in enables if o.count(".") == depth]

    snippet = [f"# {where}"]
    if by_name:
        output, *other = [o for o in outputs if o != "systemModules"]
        note = f" # {other[0]} on nix-darwin" if other else ""
        snippet.append(f"imports = [ inputs.neusis.{output}.{name} ];{note}")
    elif not enables:
        return ["The builders import it; it has no `enable`."]
    elif len(enables) > 1:
        snippet.append("# any of")
    return [md.code("\n".join(snippet + [f"{o} = true;" for o in enables]))]


def _module_pages(
    ctx: Context,
    *,
    out_dir: str,
    title: str,
    kinds: list[str],
    options: dict,
    intro: str,
    where: str,
    platforms: dict[str, str] = {},
) -> list[Entry]:
    """`platforms`: per option name, the only platform that has it."""
    modules = discover(ctx, kinds)
    options_of = _options_by_module(options, kinds)
    by_name = _imported_by_name(ctx)

    def platform(name: str) -> str:
        own = {f["kind"] for f in modules[name]}
        if own == {"nixosModules"}:
            return "NixOS"
        return "nix-darwin" if own == {"darwinModules"} else "NixOS and nix-darwin"

    for name, (main, *parts) in modules.items():
        page = f"{out_dir}/{name}.md"
        opts = options_of.get(name, {})
        outputs = {
            "NixOS": ["nixosModules"],
            "nix-darwin": ["darwinModules"],
            "NixOS and nix-darwin": _SYSTEM_KINDS,
        }[platform(name)] if kinds == _SYSTEM_KINDS else kinds

        lines = [f"# {name}", ""]
        if main["header"]:
            lines += [md.prose(main["header"]), ""]
        if kinds == _SYSTEM_KINDS:
            lines += [f"**Platform:** {platform(name)}.", ""]
        lines += ["## Usage", ""]
        lines += _usage(name, opts, name in by_name, where, outputs)
        lines += ["", f"Defined in {ctx.source_link(main['file'], main['line'])}."]
        tutorial = _tutorial_link(ctx, name, page)
        if tutorial:
            lines += ["", f"See the [{name} tutorial]({tutorial}) for a guided walkthrough."]

        if parts:
            lines += ["", "## Parts", "", "Other files that add to this module."]
        for part in parts:
            lines += ["", f"### {PurePosixPath(part['file']).name}", ""]
            lines += [md.prose(part["header"]), ""] if part["header"] else []
            lines += [f"Defined in {ctx.source_link(part['file'], part['line'])}."]

        _module_symbols(ctx, outputs, name, page)
        for o in opts:
            ctx.symbol(o, f"{page}#{md.anchor(o)}")

        lines += ["", "## Options", ""]
        if opts:
            lines += [md.option(ctx, o, opts[o], platforms.get(o)) + "\n" for o in sorted(opts)]
        else:
            lines += ["This module declares no options of its own."]
        ctx.write(page, "\n".join(lines))

    for kind in kinds:
        for prefix in _OUTPUT_PREFIXES:
            for generic in (f"{prefix}{kind}", f"{prefix}{kind}.<name>"):
                ctx.symbol(generic, f"{out_dir}/index.md")

    header = ["Module", "Summary", "Options"]
    rows = [
        [f"[{n}]({n}.md)", md.first_sentence(modules[n][0]["header"]), str(len(options_of.get(n, {})))]
        for n in sorted(modules)
    ]
    if kinds == _SYSTEM_KINDS:
        header.insert(1, "Platform")
        for row, n in zip(rows, sorted(modules)):
            row.insert(1, platform(n))
    ctx.write(f"{out_dir}/index.md", "\n".join([f"# {title}", "", intro, "", md.table(header, rows)]))
    return [Entry(n, f"{out_dir}/{n}.md") for n in sorted(modules)]


def home_modules(ctx: Context) -> list[Entry]:
    return _module_pages(
        ctx,
        out_dir="reference/home-modules",
        title="Home Manager modules",
        kinds=["homeModules"],
        options=ctx.options("home"),
        intro=(
            "Exported as `neusis.homeModules.<name>`. The builders import "
            "`homeModules.default`, which holds all of them but `secrets` and "
            "`mac-app-util`, into every home. A module changes nothing until it "
            "is enabled."
        ),
        where="in one of a user's `bundles` or `homes`",
    )


def system_modules(ctx: Context) -> list[Entry]:
    nixos, darwin = ctx.options("nixos"), ctx.options("darwin")
    return _module_pages(
        ctx,
        out_dir="reference/system-modules",
        title="System modules",
        kinds=_SYSTEM_KINDS,
        options={**nixos, **darwin},
        platforms={o: "NixOS" for o in nixos.keys() - darwin} | {o: "nix-darwin" for o in darwin.keys() - nixos},
        intro=(
            "Exported as `neusis.nixosModules.<name>` and `neusis.darwinModules.<name>`; "
            "a module for both platforms is the same under either name. The builders "
            "import `default`, which holds all of them but `secrets` and `oci-guest`, "
            "into every machine, and `secrets` where the lab has secrets. A module "
            "changes nothing until it is enabled."
        ),
        where="in a machine's `module`",
    )


def flake_module_files(ctx: Context) -> dict[str, dict]:
    """{flakeModule: {line, doc, files}} from modules/core/flakeModules.nix."""
    src = ctx.read_source(FLAKE_MODULES)
    found = {}
    for i, line in enumerate(src, start=1):
        m = re.match(r"^\s+([\w-]+)\.imports = \[", line)
        if not m:
            continue
        body = "\n".join(src[i - 1 :]).split("];")[0]
        found[m[1]] = {
            "line": i,
            "doc": nixsrc.comment_above(src, i),
            "files": [
                posixpath.normpath(posixpath.join(posixpath.dirname(FLAKE_MODULES), f))
                for f in re.findall(r"\.{1,2}/[\w./-]+\.nix", body)
            ],
        }
    return found


def flake_modules(ctx: Context) -> list[Entry]:
    lines = [
        "# flakeModules",
        "",
        "flake-parts modules for consumer repos, exported as `neusis.flakeModules.<name>`. "
        "Most fleets import `default` and `testing`, as "
        f"[examples/minimal]({ctx.source_url('examples/minimal')}) does.",
        "",
        md.code(
            "# a flake-parts module in your repo\n{ inputs, ... }: {\n"
            "  imports = [\n    inputs.neusis.flakeModules.default\n"
            "    inputs.neusis.flakeModules.testing\n  ];\n}"
        ),
    ]
    for prefix in _OUTPUT_PREFIXES:
        for generic in ("flakeModules", "flakeModules.<name>"):
            ctx.symbol(prefix + generic, "reference/flake-modules.md")
    for name, mod in flake_module_files(ctx).items():
        for prefix in _OUTPUT_PREFIXES:
            ctx.symbol(f"{prefix}flakeModules.{name}", f"reference/flake-modules.md#flakemodule-{name}")
        lines += [
            "",
            f"## `{name}` {{#flakemodule-{name}}}",
            "",
            md.prose(mod["doc"]) or "*No description in source.*",
            "",
            f"Made of {', '.join(ctx.source_link(f) for f in mod['files'])}.",
            "",
            f"Defined in {ctx.source_link(FLAKE_MODULES, mod['line'])}.",
        ]
    ctx.write("reference/flake-modules.md", "\n".join(lines))
    return []


def flake_schema(ctx: Context) -> list[Entry]:
    opts = ctx.options("flake")
    sections: dict[str, list[str]] = defaultdict(list)
    for name in sorted(opts):
        if "." in name:  # not the top-level `flake`, which usually means something else
            ctx.symbol(name, f"reference/flake-schema.md#{md.anchor(name)}")
        loc = opts[name]["loc"]
        key = ".".join(loc[:3]) if loc[:2] == ["flake", "neusis"] else ".".join(loc[:2])
        sections[key].append(name)

    lines = [
        "# flake.neusis schema",
        "",
        "The typed flake-parts options your repo writes to: users, labs with "
        "their machines, and modules of its own. Declared by `flakeModules.default`.",
        "",
        "`<name>` stands for an attribute name you choose; `*` for a list element.",
    ]
    for key in sorted(sections):
        lines += ["", f"## `{key}`", ""]
        lines += [md.option(ctx, n, opts[n]) + "\n" for n in sections[key]]
    ctx.write("reference/flake-schema.md", "\n".join(lines))
    return []
