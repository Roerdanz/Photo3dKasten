# Erzeugt das App-Icon (1024 px). Aufruf: python3 tools/make_app_icon.py icon_1024.png  (benötigt Pillow)
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import math
S=2048  # supersample, final 1024
def sc(v): return int(v*S/1024)
img=Image.new("RGBA",(S,S),(0,0,0,0))
# Squircle-Hintergrund (macOS-Raster: 824px Körper, 100px Rand)
body=Image.new("L",(S,S),0); ImageDraw.Draw(body).rounded_rectangle([sc(100),sc(100),sc(924),sc(924)],radius=sc(185),fill=255)
bg=Image.new("RGBA",(S,S))
d=ImageDraw.Draw(bg)
for y in range(S):
    t=y/S
    c=(int(22+18*t),int(26+14*t),int(48+20*t),255)
    d.line([(0,y),(S,y)],fill=c)
img.paste(bg,(0,0),body)
# Halo hinter der Platte
halo=Image.new("RGBA",(S,S),(255,170,60,0))
ImageDraw.Draw(halo).rounded_rectangle([sc(270),sc(230),sc(754),sc(800)],radius=sc(40),fill=(255,170,60,200))
halo=halo.filter(ImageFilter.GaussianBlur(sc(70)))
img=Image.alpha_composite(img,Image.composite(halo,Image.new("RGBA",(S,S),(0,0,0,0)),body))
# Leuchtende Platte mit Motiv (Sonne + Berge), Lithophanie-Stil: dunkle Stellen = dick
x0,y0,x1,y1=sc(300),sc(260),sc(724),sc(770)
W,H=x1-x0,y1-y0
panel=Image.new("RGBA",(W,H))
pd=ImageDraw.Draw(panel)
for y in range(H):
    t=y/H
    pd.line([(0,y),(W,y)],fill=(255,int(236-40*t),int(190-70*t),255))
# Sonne (hellste Stelle) mit Glanz
cx,cy,r=int(W*0.66),int(H*0.30),int(W*0.13)
glow=Image.new("RGBA",(W,H),(255,255,240,0))
ImageDraw.Draw(glow).ellipse([cx-r*2,cy-r*2,cx+r*2,cy+r*2],fill=(255,255,240,160))
glow=glow.filter(ImageFilter.GaussianBlur(r*0.7))
panel=Image.alpha_composite(panel,glow)
pd=ImageDraw.Draw(panel)
pd.ellipse([cx-r,cy-r,cx+r,cy+r],fill=(255,252,235,255))
# Berge in zwei Ebenen (amber/braun = dicker)
def mountain(points,col):
    pd.polygon([(int(px*W),int(py*H)) for px,py in points],fill=col)
mountain([(0,0.72),(0.22,0.46),(0.40,0.62),(0.58,0.40),(0.80,0.60),(1,0.50),(1,1),(0,1)],(214,130,60,255))
mountain([(0,0.84),(0.30,0.64),(0.52,0.80),(0.75,0.66),(1,0.80),(1,1),(0,1)],(150,78,34,255))
# Rahmen (dicker Rand = dunkler)
pd.rectangle([0,0,W-1,H-1],outline=(120,62,28,255),width=sc(22))
# leichte Relief-Struktur: horizontale Druckschicht-Linien
lines=Image.new("RGBA",(W,H),(0,0,0,0)); ld=ImageDraw.Draw(lines)
for y in range(0,H,sc(9)): ld.line([(0,y),(W,y)],fill=(90,40,10,22),width=sc(2))
panel=Image.alpha_composite(panel,lines)
mask=Image.new("L",(W,H),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,W-1,H-1],radius=sc(26),fill=255)
# Schatten
sh=Image.new("RGBA",(S,S),(0,0,0,0)); ImageDraw.Draw(sh).rounded_rectangle([x0+sc(10),y0+sc(24),x1+sc(10),y1+sc(24)],radius=sc(26),fill=(0,0,0,130))
sh=sh.filter(ImageFilter.GaussianBlur(sc(18)))
img=Image.alpha_composite(img,Image.composite(sh,Image.new("RGBA",(S,S),(0,0,0,0)),body))
img.paste(panel,(x0,y0),mask)
# Sockel (3D-gedruckter Fuß)
d=ImageDraw.Draw(img)
d.rounded_rectangle([sc(258),sc(752),sc(766),sc(820)],radius=sc(18),fill=(64,72,98,255))
d.rounded_rectangle([sc(258),sc(752),sc(766),sc(772)],radius=sc(10),fill=(92,102,134,255))
final=img.resize((1024,1024),Image.LANCZOS)
import sys
final.save(sys.argv[1] if len(sys.argv) > 1 else "icon_1024.png")
