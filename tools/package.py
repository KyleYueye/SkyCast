"""Build or check a SkyCast addon ZIP using just Python's standard library."""
import argparse
import re
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "SkyCast"
TOC = SOURCE / "SkyCast.toc"


def manifest():
    lines = [s.strip() for s in TOC.read_text(encoding="utf-8-sig").splitlines()]
    version = next((s.partition(":")[2].strip() for s in lines if s.startswith("## Version:")), "")
    if not re.fullmatch(r"[0-9]+(?:\.[0-9]+){2}(?:-[A-Za-z0-9.-]+)?", version):
        raise SystemExit("Invalid or missing version in SkyCast.toc")
    lua = [s for s in lines if s and not s.startswith("#")]
    if not lua or len(set(lua)) != len(lua) or not all(re.fullmatch(r"[A-Za-z0-9_-]+\.lua", s) for s in lua):
        raise SystemExit("Expected a unique list of Lua filenames in SkyCast.toc")
    if set(lua) != {p.name for p in SOURCE.glob("*.lua")}:
        raise SystemExit("TOC entries and addon Lua files differ")
    files = {}
    if r"## IconTexture: Interface\AddOns\SkyCast\Icon.tga" not in lines:
        raise SystemExit("Missing SkyCast icon in TOC")
    for name in [TOC.name, *lua, "README.md", "Icon.tga"]:
        path = SOURCE / name
        if path.is_symlink() or not path.is_file():
            raise SystemExit(f"Expected a regular file: {path}")
        files["SkyCast/" + name] = path.read_bytes()
    icon = files["SkyCast/Icon.tga"]
    if (len(icon) != 18 + 128 * 128 * 4 or icon[:3] != bytes([0, 0, 2])
            or icon[12:18] != bytes([128, 0, 128, 0, 32, 8])):
        raise SystemExit("Expected an uncompressed 128x128 BGRA icon with 8-bit alpha")
    return version, files


def verify(path, files):
    with ZipFile(path) as archive:
        if archive.testzip() or sorted(archive.namelist()) != sorted(files):
            raise SystemExit("Archive contents differ from the runtime manifest")
        for name, data in files.items():
            if archive.read(name) != data:
                raise SystemExit(f"File differs from source: {name}")
    print(f"OK: {path.name} matches all {len(files)} runtime files")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", type=Path, metavar="ZIP", help="verify an existing ZIP against the source")
    args = parser.parse_args()
    version, files = manifest()
    if args.check:
        verify(args.check, files)
        return
    output = ROOT / "dist" / f"SkyCast-{version}.zip"
    output.parent.mkdir(exist_ok=True)
    with ZipFile(output, "w") as archive:
        for name, data in files.items():
            entry = ZipInfo(name, date_time=(2024, 1, 1, 0, 0, 0))
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=ZIP_DEFLATED, compresslevel=9)
    verify(output, files)
    print(output)


if __name__ == "__main__":
    main()
