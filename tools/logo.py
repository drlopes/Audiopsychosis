# The emblem: a skull in headphones, with a sound wave where the eyes should be, torn by a glitch.
# Writes mod/r6/scripts/Audiopsychosis/Logo.reds. Needs: pip install cairocffi pillow
import cairocffi as c, math, os, sys
from PIL import Image
N=128; K=8  # cells, oversampling
def layer(draw):
    s=c.ImageSurface(c.FORMAT_A8,N*K,N*K); x=c.Context(s); x.scale(K,K); x.translate(0,11); x.set_line_join(c.LINE_JOIN_MITER); x.set_line_cap(c.LINE_CAP_BUTT); draw(x)
    im=Image.frombuffer('L',(s.get_stride(),N*K),bytes(s.get_data()),'raw','L',0,1).crop((0,0,N*K,N*K)); return im.resize((N,N),Image.BOX)
def poly(x,p,close=True):
    x.move_to(*p[0]); [x.line_to(*q) for q in p[1:]]; 
    if close: x.close_path()
def mirror(p): return p+[(128-a,b) for a,b in p[::-1]]
skull=mirror([(64,20),(48,22),(36,30),(29,43),(28,57),(31,70),(37,77),(41,79),(43,94),(48,99)])
def white(x):
    x.set_line_width(4); poly(x,skull); x.stroke()
    for a in (55,64,73): x.move_to(a,88); x.line_to(a,99); x.set_line_width(3); x.stroke()      # teeth
    poly(x,[(64,72),(59.5,81),(68.5,81)]); x.fill()                                              # nose
def cyan(x):
    x.set_line_width(5); x.arc(64,56,50,math.radians(188),math.radians(352)); x.stroke()         # band
    for f in (lambda a:a,lambda a:128-a):                                                        # cups
        poly(x,[(f(8),50),(f(16),44),(f(24),44),(f(24),78),(f(16),78),(f(8),72)]); x.set_line_width(4); x.stroke()
        poly(x,[(f(14),53),(f(19),53),(f(19),69),(f(14),69)]); x.fill()
wave=[(35,56),(43,56),(48,45),(56,68),(64,38),(72,68),(80,45),(85,56),(93,56)]
def red(x): x.set_line_join(c.LINE_JOIN_BEVEL); x.set_line_width(4); poly(x,wave,False); x.stroke()
L={k:layer(f).point(lambda v:255 if v>=128 else 0) for k,f in dict(w=white,c=cyan,r=red).items()}
g=[['']*N for _ in range(N)]
for k in 'wcr':
    for y in range(N):
        for X in range(N):
            if L[k].getpixel((X,y)): g[y][X]=k
# the wave keeps a dark margin, so it reads against skull lines
for (y0,y1,d) in ((42,47,7),(95,98,-6),(104,107,5)):    # glitch slices
    for y in range(y0,y1): g[y]=[(g[y][X-d] if 0<=X-d<N else '') for X in range(N)]
rects=[];seen=[[0]*N for _ in range(N)]
for y in range(N):
    for X in range(N):
        k=g[y][X]
        if not k or seen[y][X]: continue
        best=None; w=0
        lim=N
        for h in range(1,N-y+1):
            w=0
            while X+w<lim and g[y+h-1][X+w]==k and not seen[y+h-1][X+w]: w+=1
            if not w: break
            lim=X+w
            if best is None or w*h>best[0]*best[1]: best=(w,h)
        w,h=best; rects.append((k,X,y,w,h))
        for j in range(h):
            for i in range(w): seen[y+j][X+i]=1
print(len(rects),'shapes')
col=dict(w=(242,255,255),c=(94,246,255),r=(255,97,88)); Z=5
im=Image.new('RGB',(N*Z,N*Z),(92,36,48))
from PIL import ImageDraw
d=ImageDraw.Draw(im)
for k,X,y,w,h in rects: d.rectangle((X*Z,y*Z,(X+w)*Z-1,(y+h)*Z-1),fill=col[k])
if len(sys.argv)>1: im.save(sys.argv[1])  # optional preview picture
out=["// Audiopsychosis 1.0 - the emblem, as plain rectangles on a 128 x 128 grid.","// Generated from a drawing; edit the drawing, not this file.","module Audiopsychosis","","public abstract class SpotifyLogo {","  private static func R(parent: ref<inkCompoundWidget>, x: Float, y: Float, w: Float, h: Float, color: HDRColor) -> Void {","    let rect: ref<inkRectangle> = new inkRectangle();","    rect.SetAnchor(inkEAnchor.TopLeft);","    // A hair of overlap, so neighbours never show a seam.","    rect.SetMargin(x * 3.0, y * 3.0, 0.0, 0.0);","    rect.SetSize(w * 3.0 + 0.6, h * 3.0 + 0.6);","    rect.SetTintColor(color);","    rect.Reparent(parent);","  }","","  public static func Draw(parent: ref<inkCompoundWidget>) -> Void {"]
names=dict(w='Skull',c='Phones',r='Wave'); cols=dict(w='SpotifyPanel.White()',c='SpotifyPanel.Cyan()',r='SpotifyPanel.Red()')
for k in 'wcr': out.append('    SpotifyLogo.%s(parent, %s);'%(names[k],cols[k]))
out.append('  }')
for k in 'wcr':
    out+=['','  private static func %s(p: ref<inkCompoundWidget>, c: HDRColor) -> Void {'%names[k]]
    out+=['    SpotifyLogo.R(p, %d.0, %d.0, %d.0, %d.0, c);'%q[1:] for q in rects if q[0]==k]+['  }']
open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../mod/r6/scripts/Audiopsychosis/Logo.reds'),'w').write('\n'.join(out+['}',''])) 
