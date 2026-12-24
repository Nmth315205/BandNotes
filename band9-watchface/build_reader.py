"""Compile our offline reader with the unmodified EasyFace compiler."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import argparse, hashlib, json, struct, subprocess
import xml.etree.ElementTree as ET

FACE_ID = "366241229"
ROOT = Path(__file__).resolve().parent

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--compiler', type=Path, required=True)
    args = p.parse_args()
    output = args.output.resolve()
    if output.exists():
        raise SystemExit('Choose a fresh output directory; stale launcher files must not be included')
    app = output / 'app/_lua/reader'
    app.mkdir(parents=True)
    (output / 'images').mkdir()
    (output / 'output').mkdir()
    def card(name, size, lines, pt=18, blue=False):
        im = Image.new('RGB', size, (22,185,221) if blue else (0,0,0))
        draw = ImageDraw.Draw(im)
        font = ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf', pt)
        for i,line in enumerate(lines):
            draw.text((size[0]/2,size[1]/2+(i-(len(lines)-1)/2)*(pt+5)),line,font=font,
                      fill=(0,25,36) if blue else (235,241,248),anchor='mm')
        im.save(app / (name+'.png'))
    card('title',(168,32),['BandNotes Reader'],19)
    for i in range(10): card('digit'+str(i),(36,64),[str(i)],55)
    card('colon',(16,64),[':'],48)
    card('summary',(168,44),['Chưa có ghi chú','Đồng bộ từ iPhone'],15)
    card('hint',(168,44),['Đọc khi ngoại tuyến','Giữ lâu để đổi mặt'],15)
    card('empty',(168,180),['Chưa có ghi chú','Mở BandNotes trên','iPhone để đồng bộ'],16)
    for name,size,lines,pt in [
        ('read',(168,108),['ĐỌC','GHI CHÚ'],25),('home',(168,40),['VỀ ĐỒNG HỒ'],18),
        ('open',(168,60),['ĐỌC BÀI NÀY'],20),('back',(168,40),['DANH SÁCH BÀI'],17),
        ('prev',(74,45),['TRƯỚC'],15),('next',(74,45),['SAU'],16)]: card(name,size,lines,pt,True)
    (app/'main.lua').write_bytes((ROOT/'reader.lua').read_bytes())
    (app/'index.dat').write_bytes(b'BNR1\n0\n')
    preview=Image.new('RGB',(192,490))
    for name,point in [('title',(12,54)),('digit1',(16,110)),('digit2',(52,110)),('colon',(88,110)),
                       ('digit3',(104,110)),('digit4',(140,110)),('summary',(12,190)),('read',(12,258)),('hint',(12,390))]:
        with Image.open(app/(name+'.png')) as im: preview.paste(im,point)
    preview.save(output/'images/preview.png')
    project=ET.Element('FaceProject',DeviceType='366')
    screen=ET.SubElement(project,'Screen',Title='BandNotes Reader',Bitmap='preview.png')
    ET.SubElement(screen,'Widget',Shape='34',Name='app__lua%2Freader%2Fmain.lua',X='0',Y='0',Width='192',Height='490',Alpha='0',Visible_Src='0')
    path=output/'Reader.fprj'
    ET.ElementTree(project).write(path,encoding='utf-16',xml_declaration=True)
    compiled=output/'compiled'; compiled.mkdir()
    result=compiled/'BandNotes-Band9-reader.face'
    subprocess.run([str(args.compiler.resolve()),'-b',str(path),str(compiled),result.name,FACE_ID],cwd=args.compiler.resolve().parent,
                   check=True,timeout=90,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    data=bytearray(result.read_bytes())
    assert data[:4]==bytes.fromhex('5aa53412') and len(data)>168
    data[40:58]=FACE_ID.encode().ljust(18,b'\0')
    struct.pack_into('<I',data,4,65539)
    result.write_bytes(data)
    report={'id':FACE_ID,'version':65539,'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'physical_device_verified':False}
    (compiled/'verification.json').write_text(json.dumps(report,indent=2))
    print(json.dumps(report,indent=2))

if __name__=='__main__': main()
