"""Generate the original BandNotes face and compile with stock EasyFace.

Requires Pillow. The compiler is supplied separately from m0tral/EasyFace.
No firmware, package signature or compiler binary is patched.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import argparse
import json
import hashlib
import subprocess
import struct
import xml.etree.ElementTree as ET

FACE_ID = "366241227"
ROOT = Path(__file__).resolve().parent

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--compiler", type=Path)
    parser.add_argument("--font", type=Path, default=Path("C:/Windows/Fonts/segoeui.ttf"))
    args = parser.parse_args()
    output = args.output.resolve()
    app = output / "app/_lua/bandnotes"
    app.mkdir(parents=True, exist_ok=True)
    (output / "images").mkdir(exist_ok=True)
    (output / "output").mkdir(exist_ok=True)  # compiler's intermediate directory

    def card(name, size, lines, font_size, color=(235, 241, 248), bg=(0, 0, 0)):
        image = Image.new("RGB", size, bg)
        draw = ImageDraw.Draw(image)
        font = ImageFont.truetype(str(args.font), font_size)
        line_height = font_size + 5
        for index, line in enumerate(lines):
            draw.text((size[0] / 2, size[1] / 2 + (index - (len(lines) - 1) / 2) * line_height),
                      line, font=font, fill=color, anchor="mm")
        image.save(app / (name + ".png"))
        return image

    card("title", (168, 32), ["BandNotes v2"], 22, (94, 220, 244))
    for digit in range(10):
        card("digit" + str(digit), (36, 64), [str(digit)], 55)
    card("colon", (16, 64), [":"], 48)
    card("hint", (168, 44), ["Ghi chú của bạn", "ngay trên cổ tay"], 16, (153, 167, 185))
    card("open", (168, 108), ["MỞ", "BANDNOTES"], 23, (0, 25, 36), (22, 185, 221))
    card("ready", (168, 44), ["Chạm nút để đọc", "Giữ lâu để đổi mặt"], 15, (153, 167, 185))
    card("requested", (168, 44), ["Đã gửi yêu cầu", "Chưa mở: báo WF-02"], 14, (153, 167, 185))
    for name, code in [("noapi", "WF-03"), ("apierror", "WF-04"),
                       ("nocommand", "WF-05"), ("rejected", "WF-06")]:
        card(name, (168, 44), ["Chưa mở được app", "Báo lại mã " + code], 15, (255, 177, 137))
    (app / "main.lua").write_bytes((ROOT / "main.lua").read_bytes())

    preview = Image.new("RGB", (192, 490), (0, 0, 0))
    for name, point in [("title", (12, 54)), ("digit2", (16, 110)), ("digit3", (52, 110)),
                        ("colon", (88, 110)), ("digit2", (104, 110)), ("digit6", (140, 110)),
                        ("hint", (12, 192)), ("open", (12, 258)), ("ready", (12, 390))]:
        with Image.open(app / (name + ".png")) as image:
            preview.paste(image, point)
    preview.save(output / "preview.png")
    preview.save(output / "images/preview.png")
    project = ET.Element("FaceProject", DeviceType="366")
    screen = ET.SubElement(project, "Screen", Title="BandNotes v2", Bitmap="preview.png")
    ET.SubElement(screen, "Widget", Shape="34", Name="app__lua%2Fbandnotes%2Fmain.lua",
                  X="0", Y="0", Width="192", Height="490", Alpha="0", Visible_Src="0")
    project_path = output / "BandNotes.fprj"
    ET.ElementTree(project).write(project_path, encoding="utf-16", xml_declaration=True)
    if args.compiler:
        compiled = output / "compiled"
        compiled.mkdir(exist_ok=True)
        result = compiled / "BandNotes-Band9-launcher.face"
        subprocess.run([str(args.compiler.resolve()), "-b", str(project_path), str(compiled),
                        result.name, FACE_ID], cwd=args.compiler.resolve().parent, check=True,
                       timeout=90, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        data = bytearray(result.read_bytes())
        if len(data) < 168 or data[:4] != bytes.fromhex("5aa53412"):
            raise ValueError("Unexpected Gen2 watchface header")
        # Gen2's plain metadata header: stable ID (18-byte ASCII) and version.
        # The compiler generates its own ID; set our original face's metadata.
        data[40:58] = FACE_ID.encode("ascii").ljust(18, b"\0")
        struct.pack_into("<I", data, 4, 0x010001)
        result.write_bytes(data)
        report = {"id": FACE_ID, "device_type": 366, "width": 192, "height": 490,
                  "version": 0x010001,
                  "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest(),
                  "physical_device_verified": False}
        (compiled / "verification.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
        print(json.dumps(report, indent=2))
    print(project_path)

if __name__ == "__main__":
    main()
