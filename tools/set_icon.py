"""Swaps the icon pictures inside an exported Godot exe in place (nothing moves, so the exe stays valid)."""
import pefile,sys,io,struct
from PIL import Image
exe,png=sys.argv[1:];d=bytearray(open(exe,'rb').read());pe=pefile.PE(data=bytes(d),fast_load=True)
pe.parse_data_directories([pefile.DIRECTORY_ENTRY['IMAGE_DIRECTORY_ENTRY_RESOURCE']])
T={e.id:e for e in pe.DIRECTORY_ENTRY_RESOURCE.entries};src=Image.open(png).convert('RGBA');new={}
size={}
for g in T[14].directory.entries:
    s=g.directory.entries[0].data.struct;o=pe.get_offset_from_rva(s.OffsetToData)
    for i in range(struct.unpack_from('<H',d,o+4)[0]):
        p=o+6+14*i;w=d[p] or 256;ident=struct.unpack_from('<H',d,p+12)[0];size[ident]=(w,p)
for e in T[3].directory.entries:
    s=e.directory.entries[0].data.struct
    if e.id not in size: continue
    w,p=size[e.id];o=pe.get_offset_from_rva(s.OffsetToData)
    for colors in(None,256,128,64,32,16):
        im=src.resize((w,w),Image.LANCZOS);b=io.BytesIO()
        (im if colors is None else im.quantize(colors)).save(b,'PNG',optimize=True);b=b.getvalue()
        if len(b)<=s.Size:break
    else: print('no room',w);continue
    d[o:o+s.Size]=b+bytes(s.Size-len(b));struct.pack_into('<I',d,s.get_field_absolute_offset('Size'),len(b));struct.pack_into('<I',d,p+8,len(b));print('icon',w,colors)
open(exe,'wb').write(d)
