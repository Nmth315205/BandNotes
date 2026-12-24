"""Build an original native-action test face; no Lua or shell launcher is included.

The documented EasyFace btn_[action] convention dispatches the tap in firmware.
Compiler acceptance does not establish physical QuickApp launch compatibility.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import argparse
import hashlib
import json
import struct
import subprocess
import xml.etree.ElementTree as ET
from inspect_actions import require_action_at

FACE_ID = "366241228"
FACE_VERSION = 65538


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--compiler", type=Path, required=True)
    args = parser.parse_args()
    output = args.output.resolve()
    # Require a fresh folder so historical Lua files cannot enter the package.
    output.mkdir(parents=True, exist_ok=False)
    images = output / "images"
    images.mkdir()
    (output / "output").mkdir()
    compiled = output / "compiled"
    compiled.mkdir()
    font_path = "C:/Windows/Fonts/segoeui.ttf"

    def text(draw, point, value, size, color):
        draw.text(point, value, font=ImageFont.truetype(font_path, size), fill=color, anchor="mm")

    background = Image.new("RGB", (192, 490), "black")
    draw = ImageDraw.Draw(background)
    text(draw, (96, 68), "BandNotes v3", 23, (94, 220, 244))
    text(draw, (96, 117), "Thử mở ghi chú", 18, "white")
    text(draw, (96, 144), "từ mặt đồng hồ", 18, "white")
    text(draw, (96, 430), "Giữ lâu để đổi mặt", 15, (153, 167, 185))
    background.save(images / "background.png")

    open_image = Image.new("RGB", (168, 108), (22, 185, 221))
    draw = ImageDraw.Draw(open_image)
    text(draw, (84, 36), "MỞ", 25, (0, 25, 36))
    text(draw, (84, 72), "BANDNOTES", 23, (0, 25, 36))
    open_image.save(images / "open.png")
    control = Image.new("RGB", (168, 58), (39, 49, 64))
    text(ImageDraw.Draw(control), (84, 29), "BƯỚC CHÂN", 20, "white")
    control.save(images / "steps.png")
    preview = background.copy()
    preview.paste(open_image, (12, 205))
    preview.paste(control, (12, 340))
    preview.save(images / "preview.png")
    preview.save(output / "preview.png")

    project = ET.Element("FaceProject", DeviceType="366")
    screen = ET.SubElement(project, "Screen", Title="BandNotes v3", Bitmap="preview.png")
    for name, bitmap, x, y, width, height in [
        ("background_RGBA", "background.png", 0, 0, 192, 490),
        ("btn_[com.band11.notes]_RGBA", "open.png", 12, 205, 168, 108),
        ("btn_[steps]_RGBA", "steps.png", 12, 340, 168, 58),
    ]:
        ET.SubElement(screen, "Widget", Shape="30", Name=name, X=str(x), Y=str(y),
                      Width=str(width), Height=str(height), Alpha="255", Visible_Src="0", Bitmap=bitmap)
    project_path = output / "BandNotes-native.fprj"
    ET.ElementTree(project).write(project_path, encoding="utf-16", xml_declaration=True)
    result = compiled / "BandNotes-Band9-launcher.face"
    compiler = args.compiler.resolve()
    proc = subprocess.run([str(compiler), "-b", str(project_path), str(compiled), result.name, FACE_ID],
                          cwd=compiler.parent, check=True, timeout=90, capture_output=True, text=True,
                          creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
    if "No Errors" not in proc.stdout:
        raise RuntimeError("Compiler did not confirm a clean build: " + proc.stdout)
    data = bytearray(result.read_bytes())
    if len(data) < 168 or data[:4] != bytes.fromhex("5aa53412"):
        raise ValueError("Unexpected Gen2 header")
    # Some compiler versions silently encode unknown names as action 0 while
    # reporting No Errors. Such a file is not a functional launcher candidate.
    require_action_at(data, 12, 205)
    require_action_at(data, 12, 340)
    data[40:58] = FACE_ID.encode("ascii").ljust(18, b"\0")
    struct.pack_into("<I", data, 4, FACE_VERSION)
    result.write_bytes(data)
    report = {"id": FACE_ID, "version": FACE_VERSION, "device_type": 366,
              "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
              "native_actions": ["com.band11.notes", "steps"], "lua_widgets": 0,
              "clock": False, "physical_device_verified": False}
    (compiled / "verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
