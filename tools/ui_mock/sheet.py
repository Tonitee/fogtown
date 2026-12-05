import sys
from ui import *
O='/tmp/out'
cols=['Street HUD','Pause','Map','Character','Phone (touch)']
rows=[('Now','Current UI',[f'{CAP}/a/current_hud.png',f'{CAP}/a/current_pause.png',f'{CAP}/a/current_map.png',f'{CAP}/a/current_char.png',f'{CAP}/t/current_hud.png']),
 ('A','Clean overlay',[f'{O}/A1_street_hud.png',f'{O}/A2_pause.png',f'{O}/A3_map.png',f'{O}/A4_character.png',f'{O}/A5_phone_touch.png']),
 ('B',"Detective's phone",[f'{O}/B1_street_hud.png',f'{O}/B2_pause.png',f'{O}/B3_map_on_phone.png',f'{O}/B4_character_on_phone.png',f'{O}/B5_phone_touch.png']),
 ('C','Crisp pixel',[f'{O}/C1_street_hud.png',f'{O}/C2_pause.png',f'{O}/C3_map.png',f'{O}/C4_character.png',f'{O}/C5_phone_touch.png'])]
TW,TH,PW=640,360,780; L=260; G=16; top=90
W=L+4*(TW+G)+PW+G; H=top+len(rows)*(TH+G)+G
s=Image.new('RGBA',(W,H),(14,15,17,255))
for i,c in enumerate(cols):
    x=L+i*(TW+G)
    text(s,(x,top-24),c.upper(),inter(22,'SemiBold'),a(WHITE,0.6),spacing=2)
for r,(k,name,files) in enumerate(rows):
    y=top+r*(TH+G)
    text(s,(28,y+30),k,inter(64,'Bold'),YEL+(255,) if k!='Now' else a(WHITE,0.5))
    text(s,(28,y+120),name,inter(24,'Medium'),a(WHITE,0.85))
    for i,f in enumerate(files):
        im=Image.open(f).convert('RGBA')
        w=PW if i==4 else TW
        im=im.resize((w,TH),Image.LANCZOS if im.width>1000 else Image.NEAREST)
        s.alpha_composite(im,(L+i*(TW+G),y))
s.convert('RGB').save('/mnt/project-files/ui_modern/ui_directions_overview.png')
# one sheet per direction, full size 2x2 + phone below
for k,name,files in rows[1:]:
    sh=Image.new('RGB',(3840+48,2160+1080+64+48),(14,15,17))
    for i,f in enumerate(files[:4]):
        sh.paste(Image.open(f).convert('RGB'),(16+(i%2)*(1920+16),16+(i//2)*(1080+16)))
    sh.paste(Image.open(files[4]).convert('RGB'),(16,16+2*(1080+16)))
    sh.save(f'/mnt/project-files/ui_modern/direction_{k}_sheet.png')
