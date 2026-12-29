"""Regenerate the original test illustrations. Pillow is only a maintainer tool."""
from pathlib import Path
from PIL import Image, ImageDraw

root = Path(__file__).parent
for idx, bg in enumerate(('#c7dfd6', '#efd8af', '#15283e', '#e7c8af')):
    im = Image.new('RGB', (768, 480), bg)
    d = ImageDraw.Draw(im)
    if idx == 0:  # Ridgelines and a lake
        d.ellipse((520, 52, 623, 155), fill='#f8edc0')
        d.polygon([(0,213),(131,124),(229,201),(395,78),(553,205),(716,129),(768,163),(768,480),(0,480)], fill='#789c91')
        d.polygon([(0,284),(149,186),(308,282),(444,177),(680,297),(768,244),(768,480),(0,480)], fill='#4a7771')
        d.polygon([(0,325),(260,293),(536,321),(768,295),(768,480),(0,480)], fill='#9fc6bf')
        d.polygon([(0,298),(139,332),(227,351),(108,372),(0,370)], fill='#325955')
        for x,y,w in [(240,346,116),(532,339,85),(389,397,161),(37,424,102)]:
            d.line([(x,y),(x+w,y)],fill='#dde5cd',width=3)
    elif idx == 1:  # Arcade cut through a warm facade
        d.polygon([(0,164),(443,78),(768,120),(768,480),(0,480)],fill='#b45f42')
        d.polygon([(443,78),(768,120),(768,480),(443,480)],fill='#894d40')
        for x,h in [(42,114),(165,104),(289,94)]:
            y=248-(x//11)
            d.rounded_rectangle((x,y,x+73,y+h+70),radius=37,fill='#492f34')
            d.rectangle((x,y+42,x+73,480),fill='#492f34')
        for i in range(3):
            x=482+91*i;d.polygon([(x,187+i*5),(x+42,192+i*5),(x+42,265+i*5),(x,260+i*5)],fill='#d0946c')
        d.polygon([(0,409),(443,325),(768,368),(768,480),(0,480)], fill='#d3a47f')
        d.polygon([(443,325),(768,368),(768,402),(285,356)], fill='#9e725e')
    elif idx == 2:  # Observatory at dusk
        for x,y,r in [(84,63,2),(279,92,3),(410,55,2),(641,54,3),(177,163,2),(583,131,2),(692,197,2),(346,193,2),(186,94,1)]:
            d.ellipse((x-r,y-r,x+r,y+r), fill='#d0d7d5')
        d.ellipse((480,61,596,177),fill='#eccca0');d.ellipse((513,52,619,155),fill=bg)
        d.polygon([(0,318),(239,260),(412,299),(659,225),(768,251),(768,480),(0,480)],fill='#3d5670')
        d.polygon([(0,375),(118,331),(303,357),(483,312),(768,366),(768,480),(0,480)],fill='#294252')
        d.pieslice((146,208,359,416),180,360,fill='#c5c6b0');d.rectangle((144,312,361,326),fill='#9aa99f');d.rectangle((168,327,339,395),fill='#7a8588')
        d.line([(246,211),(246,312)],fill='#687e80',width=7)
    else:  # Ceramic vessels in a workshop
        d.rectangle((0,306,768,480),fill='#b69c81');d.rectangle((0,298,768,308),fill='#8e775f')
        d.ellipse((142,340,421,373),fill='#92795e');d.ellipse((412,335,642,360),fill='#a18c70')
        d.polygon([(188,165),(349,165),(365,274),(327,354),(215,354),(172,278)],fill='#51776e');d.ellipse((185,150,353,180),fill='#739084');d.ellipse((198,156,341,173),fill='#334b48')
        d.rounded_rectangle((455,211,586,346),radius=30,fill='#ba6a4d');d.rectangle((456,215,585,266),fill='#ba6a4d');d.ellipse((455,198,585,225),fill='#cb8865');d.ellipse((465,203,574,219),fill='#754b40')
        d.line([(210,241),(346,241)],fill='#90a391',width=5);d.line([(214,252),(343,252)],fill='#90a391',width=3)
    im.resize((384,240),Image.Resampling.LANCZOS).save(root/f'cover-{idx}.png', optimize=True)
