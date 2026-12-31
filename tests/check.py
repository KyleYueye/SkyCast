"""Static Lua 5.1 syntax and load-order check for POSIX systems. Requires Bison, Flex and cc."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory

here = Path(__file__).resolve().parent
addon = here.parent / "SkyCast"
with TemporaryDirectory(dir=here) as td:
    def execute(*cmd, **kwargs):
        return run(cmd, cwd=td, check=True, **kwargs)

    execute("bison", "-d", "-o", "parser.c", here / "lua51.y")
    execute("flex", "-o", "scanner.c", here / "lua51.l")
    execute("cc", "-std=gnu99", "parser.c", "scanner.c", "-o", "static")
    for sample in (b"local z = ", b"if false then", b"function x(a, b) c[a] = end", b"local s = [["):
        assert run(["./static"], cwd=td, input=sample, capture_output=True).returncode == 1
    files = sorted(addon.glob("*.lua"))
    toc = addon / "SkyCast.toc"
    for path in files + sorted(here.glob("*.lua")):
        print("checking", path.name, flush=True)
        data = path.read_text(encoding="utf-8-sig").encode()
        execute("./static", input=data)
    lines = toc.read_text(encoding="utf-8-sig").splitlines()
    order = [addon / line.strip() for line in lines if line.strip().endswith(".lua")]
    assert sorted(order) == files, (order, files)
    assert [f.stem for f in order] == ["Visuals", "Config", "CastView", "FlightView", "CastDriver", "FlightDriver", "Settings", "Core"]
    print("TOC lists all scripts once and matches simulated load order", flush=True)
