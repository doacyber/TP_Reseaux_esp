#!/usr/bin/env python3
# cadre.py image.png premiere_ligne derniere_ligne : cadre rouge autour de lignes de terminal (pas 21 px)
import sys
from PIL import Image, ImageDraw
f,a,b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
im = Image.open(f).convert('RGB'); W,H = im.size; L=21
y0, y1 = a*L, min(H-1, (b+1)*L+1)
bg = im.getpixel((W-2, H-2)); right = 0
for y in range(y0, y1):
    for x in range(W-1, 0, -1):
        p = im.getpixel((x, y))
        if sum(abs(p[i]-bg[i]) for i in range(3)) > 60: right = max(right, x); break
d = ImageDraw.Draw(im)
d.rectangle((1, max(0,y0-1), min(W-2, right+8), y1), outline=(230,0,0), width=3)
im.save(f)
