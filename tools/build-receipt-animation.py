import sys,math
from PIL import Image,ImageDraw
frames=[]
S=2
for n in range(30):
 im=Image.new('RGB',(600*S,100*S),'#141612');d=ImageDraw.Draw(im)
 def line(points,fill,width=3):d.line([(int(x*S),int(y*S)) for x,y in points],fill=fill,width=width*S,joint='curve')
 def ellipse(box,fill=None,outline=None,width=2):d.ellipse(tuple(int(v*S) for v in box),fill=fill,outline=outline,width=width*S)
 x=240+int(75*math.sin(n/30*math.pi*2));y=4+math.sin(n/30*math.pi*4)*1.5
 for i in range(6):
  a=((i*105-n*5)%640)-25
  line([(a,88),(a+35,88)],'#383d32',1)
 for j,length in enumerate([48,34,24]):line([(x-85-length,40+j*12),(x-85,40+j*12)],'#ff871c',2)
 ellipse((x-48,64+y,x-18,94+y),'#141612','#f3f5eb',3);ellipse((x+43,64+y,x+73,94+y),'#141612','#f3f5eb',3)
 ellipse((x-37,75+y,x-29,83+y),'#ff871c');ellipse((x+54,75+y,x+62,83+y),'#ff871c')
 line([(x-33,79+y),(x-9,46+y),(x+20,61+y),(x+58,79+y)],'#f3f5eb',4)
 line([(x-20,64+y),(x+27,64+y),(x+35,34+y),(x+49,34+y)],'#f3f5eb',4)
 line([(x-7,48+y),(x+4,23+y),(x+23,39+y),(x+38,39+y)],'#f3f5eb',5)
 ellipse((x-1,1+y,x+21,23+y),'#ff871c')
 d.rounded_rectangle((int((x-56)*S),int((20+y)*S),int((x-18)*S),int((52+y)*S)),radius=5*S,fill='#ff871c')
 line([(x-45,29+y),(x-29,29+y)],'#fff5e7',2);line([(x-45,35+y),(x-33,35+y)],'#fff5e7',2)
 im=im.resize((600,100),Image.Resampling.LANCZOS).quantize(colors=48)
 frames.append(im)
frames[0].save('assets/email/swift-receipt-motion.gif',save_all=True,append_images=frames[1:],duration=85,loop=0,optimize=True,disposal=2)
print('Receipt animation created')
