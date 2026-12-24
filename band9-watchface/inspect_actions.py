"""Read native action metadata from an ordinary, single-slot Gen2 watchface.

Only plain resource tables are read. No image extraction or firmware access.
Layout reference: wsx68696/UnpackMiColorFace/Decompiler/FaceV2Decompiler.cs
"""
import argparse
import json
from pathlib import Path
import struct


def inspect_actions(data):
    def region(offset, size):
        if offset < 0 or size < 0 or offset + size > len(data):
            raise ValueError("Native action metadata is out of bounds")
        return data[offset:offset + size]

    def u32(offset):
        return struct.unpack("<I", region(offset, 4))[0]

    region(0, 168)
    if data[:4] != bytes.fromhex("5aa53412") or data[0x1c] != 1:
        raise ValueError("Expected a plain single-slot Gen2 watchface")
    slot = 0xa8 + 4 * (data[0x18] + data[0x1d])
    sections = slot + 8
    region(sections, 80)

    def records(section, minimum):
        count = u32(sections + section * 8)
        table = u32(sections + section * 8 + 4)
        if count > 4096:
            raise ValueError("Native table has too many entries")
        region(table, count * 16)
        result = []
        for i in range(count):
            entry = table + i * 16
            record_id, offset, size = u32(entry), u32(entry + 8), u32(entry + 12)
            if size < minimum:
                raise ValueError("Native record is too short")
            region(offset, size)
            result.append((record_id, offset))
        return result

    routes = {}
    for record_id, offset in records(9, 48):
        if record_id in routes:
            raise ValueError("Duplicate native action ID")
        routes[record_id] = {"id": record_id, "action": u32(offset + 0x28),
                             "app": u32(offset + 0x2c)}
    result = []
    for _, offset in records(0, 8):
        target = u32(offset)
        if target >> 24 != 9:
            continue
        if target not in routes:
            raise ValueError("Native element references a missing action")
        x, y = struct.unpack("<HH", region(offset + 4, 4))
        result.append(dict(routes[target], x=x, y=y))
    return result


def require_action_at(data, x, y):
    matches = [a for a in inspect_actions(data) if (a["x"], a["y"]) == (x, y)]
    if len(matches) != 1 or matches[0]["action"] == 0:
        raise ValueError(f"Compiler did not produce a nonzero native action at ({x}, {y})")
    return matches[0]


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("file", type=Path)
    args = parser.parse_args()
    print(json.dumps(inspect_actions(args.file.read_bytes()), indent=2))
