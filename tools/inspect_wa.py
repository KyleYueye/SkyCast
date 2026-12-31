"""Read one !WA:2! export offline. Only display visual fields, never run Lua."""

import argparse
import io
import json
import string
import struct
import sys
import zlib
from pathlib import Path


ALPHABET = string.ascii_letters + string.digits + "()"
VALUES = {char: i for i, char in enumerate(ALPHABET)}
MAX_INPUT = 1_048_576
MAX_RAW = 2_097_152


def inflate(text):
    if not text.startswith("!WA:2!"):
        raise ValueError("需要一个以 !WA:2! 开头的原始导出串")
    # LibDeflate's printable representation packs six bits, low bits first.
    payload = bytearray()
    bits = count = 0
    for char in text[6:]:
        if char not in VALUES:
            raise ValueError("导出串中含非法字符、换行或多个导出串")
        bits |= VALUES[char] << count
        count += 6
        if count >= 8:
            payload.append(bits & 255)
            bits >>= 8
            count -= 8
    if bits or count == 6:
        raise ValueError("导出串尾部无效")
    stream = zlib.decompressobj(-15)
    data = stream.decompress(payload, MAX_RAW + 1)
    if len(data) > MAX_RAW:
        raise ValueError("解压后的数据超过 2 MiB")
    if not stream.eof or stream.unused_data or stream.unconsumed_tail:
        raise ValueError("压缩数据不完整或有多余内容")
    return data


def deserialize(data):
    """Subset of LibSerialize used in WA exports. References are one-based."""
    source = io.BytesIO(data)
    strings, tables = [None], [None]
    remaining = 150_000

    def take(size):
        chunk = source.read(size)
        if len(chunk) != size:
            raise ValueError("序列化数据意外结束")
        return chunk

    def number(size=1):
        return int.from_bytes(take(size), "big")

    def read(depth=0):
        nonlocal remaining
        remaining -= 1
        if depth >= 60 or remaining < 0:
            raise ValueError("数据层级过深或对象过多")
        header = number()
        pairs = 0
        if header & 1:
            return header >> 1
        if header & 2:
            kind, size = (header >> 2) & 3, header >> 4
            if kind == 3:  # Embedded mixed table
                size, pairs = size % 4 + 1, size // 4 + 1
        elif header & 4:
            return ((header >> 4) + 16 * number()) * (-1 if header & 8 else 1)
        else:
            tag = header >> 3
            if tag == 0:
                return None
            if tag < 9:
                return number((2, 3, 4, 8)[(tag - 1) // 2]) * (1 if tag % 2 else -1)
            if tag == 9:
                return struct.unpack(">d", take(8))[0]
            if tag <= 11:
                return float(take(number())) * (1 if tag == 10 else -1)
            if tag <= 13:
                return tag == 12
            kind, width = divmod(tag - 14, 3)
            size = number(width + 1)
            if kind == 3:
                pairs = number(width + 1)
            if kind in (4, 5):
                refs = strings if kind == 4 else tables
                if not 0 < size < len(refs):
                    raise ValueError("字符串或表引用无效")
                return refs[size]

        if kind == 0:
            value = take(size).decode("utf-8", errors="replace")
            if size > 2:
                strings.append(value)
            return value
        table = {}
        tables.append(table)
        if kind in (2, 3):
            for i in range(1, size + 1):
                table[i] = read(depth + 1)
        for _ in range(size if kind == 1 else pairs):
            key = read(depth + 1)
            if not isinstance(key, (int, float, str)):
                raise ValueError("不支持此表键类型")
            table[key] = read(depth + 1)
        return table

    if number() not in (1, 2):
        raise ValueError("不支持此序列化版本")
    obj = read()
    if source.tell() != len(data) or not isinstance(obj, dict) or not isinstance(obj.get("d"), dict):
        raise ValueError("需要单个有效的 WA 配置")
    return obj


FIELDS = (
    "id", "regionType", "type", "width", "height", "xOffset", "yOffset", "zoom",
    "alpha", "model_fileId", "model_alpha", "model_visible", "model_x", "model_y",
    "model_z", "rotation", "bar_model_clip", "bar_model_attach", "bar_model_stretch",
    "texture", "atlas", "foregroundTexture", "backgroundTexture", "sparkTexture",
    "glowType", "glow", "glowDuration",
)


def appearance(region):
    result = {}
    for key in FIELDS:
        value = region.get(key)
        if isinstance(value, str) and value:
            result[key] = value[:160]
        elif isinstance(value, (int, float)):
            result[key] = value
    return result


def inspect(obj):
    children = obj.get("c") or {}
    if not isinstance(children, dict) or len(children) > 2000:
        raise ValueError("子部件列表无效或超过 2000 项")
    total = 0
    for index, region in [(0, obj["d"]), *children.items()]:
        if not isinstance(region, dict):
            raise ValueError("子部件格式无效")
        fields = appearance(region)
        parts = region.get("subRegions") or {}
        if not isinstance(parts, dict):
            raise ValueError("子图层格式无效")
        total += len(parts)
        if total > 10000:
            raise ValueError("子图层总数超过 10000")
        sub = [appearance(p) for p in parts.values() if isinstance(p, dict)]
        visible = [p for p in sub if len(p) > 1]
        if visible:
            fields["subRegions"] = visible
        fields["index"] = index if isinstance(index, int) else None
        print(json.dumps(fields, ensure_ascii=False, allow_nan=False))


def main():
    parser = argparse.ArgumentParser(description="离线查看单个 WA 的外观参数，每行一个部件，索引 0 为根部件。")
    parser.add_argument("file", type=Path, help="仅含一个 !WA:2! 导出串的 UTF-8 文本")
    args = parser.parse_args()
    try:
        with args.file.open("rb") as source:
            raw = source.read(MAX_INPUT + 1)
        if len(raw) > MAX_INPUT:
            raise ValueError("输入文件超过 1 MiB")
        inspect(deserialize(inflate(raw.decode("utf-8-sig").strip())))
    except (ValueError, OSError, zlib.error) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    main()
