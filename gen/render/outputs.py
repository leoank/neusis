"""Reference page for the flake's packages."""

from __future__ import annotations

from . import md
from .context import Context, Entry


def packages(ctx: Context) -> list[Entry]:
    pkgs = ctx.meta["packages"]
    lines = [
        "# Packages",
        "",
        md.code("nix run github:leoank/neusis#<name>", "sh"),
        "",
        md.table(["Package", "Description"], [[f"`{n}`", pkgs[n]] for n in sorted(pkgs)]),
    ]
    ctx.write("reference/outputs.md", "\n".join(lines))
    return []
