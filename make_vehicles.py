"""Original mobile field services, editable glTF 2.0. No external assets."""
import math,struct,json
from math import sin,cos,pi
from pathlib import Path
import numpy as np
out=Path('game/assets')
pieces=[];faces=[];colors=[]
def tone(c,a=1.):
 if type(c)==str:c=bytes.fromhex(c)
 return tuple(min(255,max(0,int(ch*a))) for ch in c)
def tri(a,b,c,col):
 faces.append((a,b,c));colors.append(col)
def quad(a,b,c,d,col):
 tri(a,b,c,col);tri(a,c,d,col)
def box(x,y,z,w,h,d,col,ang=0,shade=True):
 c=cos(ang);s=sin(ang);u=w*.5*c;v=w*.5*s;m=d*.5*c;n=d*.5*s
 pts=[(x-u+n,y,z-v-m),(x+u+n,y,z+v-m),(x+u-n,y,z+v+m),(x-u-n,y,z-v+m)]
 a,b,e,f=pts;g,j,k,l=[(i,y+h,t) for i,_,t in pts]
 if y>=.02:quad(a,b,e,f,tone(col,.72))
 quad(a,g,j,b,col);quad(e,k,l,f,col)
 quad(b,j,k,e,tone(col,.91));quad(f,l,g,a,tone(col,.91))
 quad(g,l,k,j,tone(col,1.06) if shade else col)
def rod(p,q,rad,top,col,n=6):
 x,y,z=p;X,Y,Z=q
 t=math.hypot(x-X,z-Z)
 a=math.atan2(Z-z,X-x);b=math.atan2(Y-y,t)
 u,v,w=-sin(a),0,cos(a)
 i,j,k=-sin(b)*cos(a),cos(b),-sin(b)*sin(a)
 def pt(x,y,z,r,theta):
  g=r*sin(theta);h=r*cos(theta)
  return (x+u*g+i*h,y+v*g+j*h,z+w*g+k*h)
 for s in range(n):
  t0=2*pi*s/n;t1=t0+2*pi/n
  A=pt(x,y,z,rad,t0);B=pt(x,y,z,rad,t1);D=pt(X,Y,Z,top,t0);E=pt(X,Y,Z,top,t1)
  quad(A,B,E,D,col)
  if top>0:tri(D,E,q,col)
def flush(name):
 if not faces:return
 pieces.append((name,np.array(faces,np.float32),np.array(colors,np.uint8)))
 faces.clear();colors.clear()
# Geometry in local axes. The truck faces +X and the wheel axle is Z.
for team in range(2):
 for med in range(2):
  paint=tone(['596142','606e72'][team])
  cloth=tone(['a3976c','818580'][team])
  stripe=tone(['68c3ed','f08669'][team])
  mid=tone(paint,.76)
  rubber=tone('262522')
  ink=tone('303232')
  glass=tone('405763')
  pale=tone('e7dbb7')
  # frame, bumper, chassis, axle housings
  box(-.07,.59,0,6.12,.34,1.88,mid)
  for a in [-2.26,-1.00,2.1]:
   rod((a,.584,-1.12),(a,.584,1.12),.132,.132,ink,8)
  for a in [-3.15,3.15]:
   box(a,.72,0,.2,.22,2.43,mid)
   box(a,.92,0,.15,.06,2.43,paint)
   for z in [-1,1]:
    box(a*1.034,.72,z,.018,.2,.35,pale)
  # cab, raised hood and grille
  box(1.02,.92,0,1.52,1.12,2.02,paint)
  box(1.02,2.,0,1.52,.62,2.,glass)
  box(1.02,2.59,0,1.74,.178,2.24,paint)
  box(1.02,2.77,0,1.55,.05,2.,tone(paint,1.08))
  box(1.84,1.92,0,.05,.68,.054,mid)
  box(2.42,.97,0,1.32,.82,1.45,paint)
  box(2.39,1.79,0,1.34,.075,1.34,tone(paint,1.11))
  box(3.086,1.,0,.021,.68,1.14,ink)
  for a in range(-5,6):box(3.105,1.04,a*.098,.029,.66,.041,tone(paint,1.08))
  for k in [-1,1]:
   box(2.08,1.23,k*.97,1.67,.126,.77,paint)
   box(.824,.64,k*1.12,1.14,.11,.44,mid)
   for x in [.33,1.72]:box(x,1.95,k*1.004,.15,.71,.092,paint)
   box(1.04,1.95,k*1.014,.06,.71,.058,paint)
   box(1.1,1.985,k*1.016,1.4,.052,.059,tone(paint,.72))
   box(.62,1.84,k*1.023,.21,.062,.059,ink)
   box(.99,1.44,k*1.02,.62,.19,.05,stripe)
   rod((1.68,1.93,k*1.01),(1.83,2.24,k*1.34),.03,.03,mid)
   box(1.83,2.18,k*1.34,.07,.29,.17,mid)
   rod((2.72,1.48,k*.958),(2.93,1.48,k*.958),.169,.184,mid,10)
   rod((2.93,1.48,k*.958),(2.98,1.48,k*.958),.13,.124,tone('ffe1a0'),10)
   box(-3.092,1.05,k*.98,.09,.13,.16,tone('bd6645'))
   for i in range(5):box(2.02+.092*i,1.424,k*.732,.046,.262,.015,mid)
  # raised deck
  box(-1.48,.93,0,3.32,.325,2.23,paint)
  for k in [-1,1]:
   box(-1.48,1.21,k*1.06,3.38,.118,.63,mid)
   box(-1.48,1.313,k*1.06,3.35,.055,.61,paint)
  if not med:
   for j in range(4):box(-1.5,1.28+j*.15,0,3.28,.134,2.23,tone(paint,1+j*.029))
   curve=[(-1.104,1.8),(-1.104,2.55),(-.88,2.86),(-.45,3.01),(.45,3.01),(.88,2.86),(1.104,2.55),(1.104,1.8)]
   for j,((z,y),(zz,yy)) in enumerate(zip(curve,curve[1:])):
    quad((-3.12,y,z),(-3.12,yy,zz),(.144,yy,zz),(.144,y,z),tone(cloth,1+.12*(3-abs(j-3))/3))
    for k in [-3.12,.144]:
     tri((k,y,z),(k,yy,zz),(k,1.8,0),tone(cloth,.83))
    for a in [-3.064,-2.36,-1.51,-.66,.08]:
     rod((a,y,z),(a,yy,zz),.034,.034,tone(cloth,.7),5)
   for k in [-1,1]:
    for x in [-3.063,-2.36,-1.51,-.66,.08]:
     box(x,1.32,k*1.13,.086,.51,.055,mid)
     rod((x,1.83,k*1.13),(x+.18,1.59,k*1.14),.02,.02,tone('c6ae77'))
   box(-3.129,1.94,0,.032,.7,1.59,tone('494638'))
   box(-3.132,2.59,0,.035,.08,1.72,tone(cloth,1.05))
  else:
   box(-1.49,1.255,0,3.38,1.71,2.23,tone('beb798'))
   box(-1.49,2.966,0,3.408,.105,2.29,tone('d2c9af'))
   box(-1.49,3.072,0,3.27,.064,2.18,tone('e5dbbe'))
   box(-1.49,3.15,0,1.62,.023,1.62,pale)
   box(-1.49,3.181,0,1.37,.024,.432,tone('38776a'))
   box(-1.49,3.189,0,.432,.024,1.37,tone('38776a'))
   for k in [-1,1]:
    box(-1.49,1.45,k*1.122,3.37,.12,.021,paint)
    box(-1.49,1.68,k*1.13,1.24,1.23,.021,pale)
    box(-1.49,1.783,k*1.149,.35,.99,.021,tone('38776a'))
    box(-1.49,2.12,k*1.151,.99,.35,.023,tone('38776a'))
    for i in [-2.81,-.2]:
     box(i,2.45,k*1.13,.47,.29,.048,glass)
    box(-3.193,1.32,k*.53,.04,1.56,1.02,tone('9c9b82'))
    box(-3.22,2.14,k*.53,.02,.56,.68,glass)
    box(-3.23,1.82,k*.138,.036,.16,.07,ink)
  flush('Vehicle%d%d'%(team,med))
 # wheel pointing out +z
 rod((0,0,-.209),(0,0,.126),.59,.59,rubber,20)
 rod((0,0,.126),(0,0,.183),.59,.521,tone('383630'),20)
 rod((0,0,.183),(0,0,.209),.328,.306,paint,16)
 rod((0,0,.21),(0,0,.255),.132,.11,mid,12)
 for j in range(6):
  a=j*pi/3
  x,y=.224*cos(a),.224*sin(a)
  rod((x,y,.207),(x,y,.234),.032,.032,tone('b9af91'),5)
 for j in range(16):
  a=j*pi/8
  x,y=.471*cos(a),.471*sin(a)
  rod((x,y,.18),(x,y,.19),.023,.023,tone('212320'),5)
 flush('Rim%d'%team)
# Toy-scale fictional armored units, one stylised palette per side.
def bevel(x,z,y0,y1,L,W,l,w,cut,col,shift=0.):
 def contour(X,Y,Z,a,b,t):
  a*=.5;b*=.5
  c=min(a*.84,b*.854,t)
  return [(X+h,Y,Z+j) for h,j in [(a-c,-b),(a,-b+c),(a,b-c),(a-c,b),(-a+c,b),(-a,b-c),(-a,-b+c),(-a+c,-b)]]
 a=contour(x,y0,z,L,W,cut)
 b=contour(x+shift,y1,z,l,w,cut)
 for i in range(8):
  j=(i+1)%8
  quad(a[i],b[i],b[j],a[j],tone(col,1. if i%2 else .93))
  tri(b[j],b[i],(x+shift,y1,z),tone(col,1.06))
  tri(a[i],a[j],(x,y0,z),tone(col,.77))
def band(x,y,z,length,width,end,paint,edge):
 for side in (-1,1):
  a=z+side*end
  h=y*.50
  rounded=[(-length/2,h*.33),(-length/2+.24,h*.91),(length/2-.23,h*.91),(length/2,h*.43),(length/2-.04,-h*.12),(length/2-.6,-h*.91),(-length/2+.64,-h*.91),(-length/2,-h*.13)]
  inner=[(X*.956,Y*.628) for X,Y in rounded]
  def at(p,d):return (x+p[0],h+p[1]+.017,a+d*side)
  for j in range(len(rounded)):
   i=j-1
   quad(at(rounded[i],-width/2),at(rounded[j],-width/2),at(rounded[j],width/2),at(rounded[i],width/2),edge)
   quad(at(rounded[i],width/2),at(rounded[j],width/2),at(inner[j],width/2),at(inner[i],width/2),tone(edge,1.18))
   tri(at(inner[i],-.08),at(inner[j],-.08),at((0,0),-.08),tone('34312c'))
  box(x,2*h-.036,a,length-.01,.095,width+.04,paint)
# Two original stylised medium units in the same game-sized envelope.
# Each part is a single draw surface. Details use vertex colours, no textures.
def oval_stack(rings,col,count=16):
    loops=[]
    for y,x,rx,rz in rings:
        loops.append([(x+rx*cos(i*2*pi/count),y,rz*sin(i*2*pi/count)) for i in range(count)])
    for idx,(lo,hi) in enumerate(zip(loops,loops[1:])):
        for j in range(count):
            i=j-1
            quad(lo[i],hi[i],hi[j],lo[j],tone(col,1.+.04*idx))
    y,x,_,_=rings[-1]
    for j in range(count):tri(loops[-1][j],loops[-1][j-1],(x,y,0),tone(col,1.10))

def star(x,y,z,r,paper,horizontal=False):
    def tip(j):
        a=pi*.5+j*pi*.2
        q=r*(.412 if j%2 else 1.)
        return (x+cos(a)*q,y,z+sin(a)*q) if horizontal else (x+cos(a)*q,y+sin(a)*q,z)
    for i in range(10):tri((x,y,z),tip(i),tip(i+1),paper)

def medium_unit(t):
    col=tone(['626c40','b49861'][t])
    bright=tone(col,1.13)
    shade=tone(col,.72)
    green=tone('626541')
    rust=tone('894d34')
    metal=tone('383b38')
    shadow=tone('272623')
    warm=tone('75603b')
    chalk=tone('e7e1c7')
    canvas=tone(['998458','7b7350'][t])
    band(0,1.3,0,5.85,.64,1.151,shade,tone('4a453b'))
    flush('Belt%d4'%t)
    bevel(-.02,0,.43,1.34,4.87,1.77,5.69,2.25,.25,shade)
    if not t:
        oval_stack([(.85,-.06,2.64,1.02),(1.24,-.02,2.91,1.24),(1.42,-.01,2.95,1.24)],col)
        bevel(-.06,0,1.28,1.99,5.97,2.59,4.64,2.31,.30,col,-.329)
        bevel(-.15,0,1.98,2.037,3.54,2.31,3.36,2.24,.19,bright)
        star(-1.92,2.01,0,.44,chalk,True)
    else:
        bevel(-.05,0,1.21,1.66,5.98,2.81,5.46,2.69,.13,col,-.23)
        bevel(-.047,0,1.65,1.977,4.68,2.704,4.45,2.62,.092,bright,-.092)
        box(.06,1.977,0,3.96,.053,2.48,col)
        box(1.72,1.59,0,1.08,.12,2.36,shade)
        for i in range(4):box(1.8+i*.27,1.69,0,.16,.022,.86,tone('615847'))
    for side in (-1,1):
        s=side
        box(0,1.26,s*1.193,5.92,.109,.734,bright)
        for j in range(3 if not t else 4):
            x=(-1.825+j*1.825) if not t else (-2.016+j*1.344)
            box(x,.71,s*1.39,.69 if not t else .46,.286,.174,shade)
            box(x,1.,s*1.39,.257,.26,.139,col)
            rod((x,.938,s*1.43),(x,.938,s*1.493),.116,.111,bright,9)
        if t:
            for j in range(5):
                x=-2.153+j*1.08
                c=tone(col,[.912,.99,1.,.945,1.04][j])
                box(x,.769,s*1.604,1.036,.763,.075,c)
                # Large, irregular brush marks remain legible at RTS scale.
                z=s*1.644
                lean=.24 if j%2 else -.28
                a=x-.11-lean*.55
                quad((a-.204,.78,z),(a+.061,.78,z),(a+.21+lean,1.522,z),(a-.118+lean,1.522,z),green if j!=3 else rust)
                tri((a-.204,.78,z),(a-.24,1.22,z),(a-.037+lean,1.432,z),green if j!=3 else rust)
                for off in [-.405,.405]:box(x+off,1.415,s*1.644,.049,.043,.018,shade)
            for x in (-1.936,1.815):box(x,1.546,s*1.262,.69,.32,.412,shade)
        else:
            for x in [-2.26,-1.47]:
                box(x,1.398,s*1.31,.73,.318,.402,tone(canvas,.933))
                box(x,1.689,s*1.31,.75,.054,.435,canvas)
                for dx in [-.21,.21]:box(x+dx,1.39,s*1.31,.047,.362,.443,shade)
            box(.12,1.393,s*1.266,2.03,.115,.129,dark_olive)
            for j in range(9):box(-.95+j*.255,1.259,s*1.57,.087,.067,.041,shade)
        box(-2.086,1.995,s*.698,1.14,.083,.643,shade)
        for j in range(7):box(-2.562+j*.151,2.074,s*.698,.075,.026,.55,col)
        box(-2.74,1.311,s*1.33,.273,.156,.286,shade)
        box(-2.885,1.356,s*1.33,.034,.09,.164,tone('9a4031'))
        box(2.535,1.354,s*1.21,.075,.23,.124,shade)
        rod((2.467,1.581,s*1.21),(2.677,1.581,s*1.21),.131,.124,col,9)
        rod((2.678,1.581,s*1.21),(2.709,1.581,s*1.21),.095,.092,tone('f4df9b'),9)
        box(2.803,1.062,s*.724,.226,.194,.152,shade)
        # Rolled cloth and straps at the rear.
        for j in range(2):
            z=s*(.258+j*.523)
            box(-2.696,1.635,z,.389,.373,.459,tone(canvas,.96+j*.11))
            box(-2.696,1.635,z,.401,.381,.064,warm)
    rod((-2.543,2.209,-1.067),(-2.543,2.209,1.067),.163,.169,canvas,9)
    for z in (-.838,0,.838):rod((-2.543,2.209,z-.04),(-2.543,2.209,z+.04),.177,.177,shade,9)
    flush('Vehicle%d4'%t)
    rod((0,0,0),(0,.14,0),.93,.917,shade,16)
    if not t:
        oval_stack([(.091,-.093,1.23,.944),(.287,-.142,1.35,1.04),(.744,-.145,1.274,.994),(.938,-.184,1.218,.918),(1.048,-.25,.947,.739)],col,20)
        for side in [-1,1]:
            star(-.175,.552,side*1.047,.357,chalk)
            box(-.84,.388,side*.841,.237,.108,.043,shade)
            box(-.84,.429,side*.869,.148,.037,.019,chalk)
        box(-1.29,.306,0,.594,.417,1.418,shade)
        for j in range(3):
            z=(j-1)*.436
            box(-1.446,.415,z,.414,.433,.409,tone(canvas,.98+.04*j))
            box(-1.446,.414,z,.43,.45,.066,warm)
    else:
        bevel(-.09,0,.1,.888,2.448,2.047,2.193,1.857,.367,col,-.128)
        bevel(-.17,0,.886,.98,2.331,1.887,2.108,1.794,.321,bright)
        box(-1.297,.214,0,.592,.593,1.413,shade)
        box(-1.302,.793,0,.615,.061,1.465,col)
        for side in [-1,1]:
            z=side*1.079
            box(-.243,.209,z,1.832,.73,.085,col)
            box(-.241,.207,z,.041,.717,.098,shade)
            for x in [-.853,.435]:
                quad((x-.269,.212,side*1.124),(x+.054,.212,side*1.124),(x+.22,.934,side*1.124),(x-.041,.934,side*1.124),green)
            tri((-.84,.93,side*1.125),(-.39,.93,side*1.125),(-.47,.623,side*1.125),rust)
            for w,h in [(.468,.164),(.166,.466)]:box(-.23,.561-h*.5,side*1.131,w,h,.014,chalk)
            for w,h in [(.395,.094),(.094,.395)]:box(-.23,.561-h*.5,side*1.147,w,h,.02,shadow)
    box(.946,.255,0,.476,.659,1.038,shade)
    bevel(1.092,0,.286,.896,.465,.966,.433,.784,.113,col)
    rod((-.46,.905,.225),(-.46,1.242,.225),.391,.349,shade,14)
    rod((-.46,1.222,.225),(-.46,1.287,.225),.367,.359,bright,14)
    for i in range(6):
        a=i*pi/3
        box(-.46+.345*cos(a),1.122,.225+.345*sin(a),.067,.079,.129,metal,a)
    for i in range(3):box(.32+i*.089,1.019,.347,.059,.079,.29,shade)
    rod((-1.056,.85,.39),(-1.145,2.23,.421),.023,.008,metal,5)
    flush('Crown%d4'%t)
    # Independent moving silhouette and small rooftop prop. Game units only.
    end=3.63 if not t else 4.18
    rod((.886,.586,0),(1.47,.586,0),.241,.178,bright,12)
    rod((1.36,.586,0),(end,.586,0),.132,.087,tone(col,1.05),12)
    if t:
        for x in [2.28,3.052]:rod((x,.586,0),(x+.219,.586,0),.123,.125,green,12)
        rod((end-.23,.586,0),(end,.586,0),.156,.14,shade,10)
    else:rod((end-.123,.586,0),(end,.586,0),.101,.102,shade,10)
    rod((end,.586,0),(end+.01,.586,0),.074,.074,shadow,10)
    flush('Throw%d4'%t)
    rod((0,-.388,0),(0,.013,0),.063,.047,shade,8)
    box(-.056,-.056,0,.542,.173,.147,metal)
    box(-.091,-.119,-.163,.238,.243,.19,green)
    box(-.105,.097,0,.353,.032,.159,shade)
    rod((.211,.041,0),(.92,.041,0),.046,.028,metal,8)
    flush('Echo%d4'%t)
    rod((0,0,-.08),(0,0,.077),.492,.492,shadow,16)
    rod((0,0,.077),(0,0,.112),.39,.372,col,16)
    rod((0,0,.112),(0,0,.151),.256,.239,shade,12)
    rod((0,0,.151),(0,0,.181),.113,.088,bright,10)
    for j in range(6):
        x,y=.29*cos(j*pi/3),.29*sin(j*pi/3)
        rod((x,y,.11),(x,y,.12),.049,.045,shadow,6)
    flush('Road%d4'%t)
dark_olive=tone('424635')
for t in range(2):
 for k in range(2,6):
  if k==4:
   medium_unit(t)
   continue
  col=tone([['71784c','7a754f','626c43','606848'],['656f73','78796b','596468','6c7172']][t][k-2])
  dull=tone(col,.72)
  dark=tone('393e39');binding=tone('38352f');trim=tone('b6aa89')
  stripe=tone('7ac5e4' if not t else 'e8876b')
  white=tone('e7dbb8')
  L=[4.81,5.72,5.85,6.45][k-2]
  W=[2.17,2.38,2.96,3.38][k-2]
  H=[1.59,1.74,1.92,2.14][k-2]
  if k==2:
   bevel(-.14,0,.61,1.04,L*.93,W*.72,L,W,.31,dull)
   bevel(-.14,0,1.04,H,L,W,L*.8,W*.79,.42,col,-.2)
   bevel(.64,0,H,H+.29,1.54,1.58,1.13,1.3,.28,col)
   box(1.206,H+.109,0,.11,.14,1.07,dark)
   for x in [-1.66,0.,1.54]:
    rod((x,.57,-1.06),(x,.57,1.06),.1,.1,dark)
   for side in [-1,1]:
    box(-.12,1.16,side*1.04,L+.08,.126,.54,col)
    box(-1.43,1.28,side*.94,1.12,.24,.31,dull)
    box(.52,1.265,side*1.017,.33,.23,.04,stripe)
   box(-1.62,1.604,0,.71,.082,1.35,dull)
  elif k==3:
   band(-.92,1.17,0,3.82,.48,1.,dull,binding)
   flush("Belt%d%d"%(t,k))
   bevel(0,0,.58,1.24,L-.5,W*.75,L,W,.16,dull)
   bevel(-.64,0,1.239,H+.46,4.4,W,4.08,1.99,.23,col)
   bevel(1.98,0,1.17,1.62,1.74,1.81,1.41,1.56,.16,col)
   bevel(.98,0,H+.39,H+.9,1.36,1.97,1.14,1.74,.19,col)
   box(1.591,H+.57,0,.086,.2,1.48,tone('3c484b'))
   for s in [-1,1]:
    box(2.016,1.161,s*1.058,1.55,.13,.69,col)
    box(-.78,1.348,s*1.192,3.4,.175,.064,stripe)
    box(-1.71,1.53,s*1.15,1.13,.53,.215,dull)
    box(-1.71,2.045,s*1.15,1.15,.06,.24,tone(col,1.1))
    box(-.52,1.73,s*1.15,.82,.39,.15,tone('817356'))
    box(.91,2.31,s*.932,.65,.235,.085,tone('3f494e'))
   rod((2.02,.58,-1.14),(2.02,.58,1.14),.12,.12,binding)
   for j in range(8):box(2.796,1.07,(j-3.5)*.167,.052,.396,.095,dark)
   rod((-2.08,2.08,-.8),(-2.16,4.41,-.86),.045,.019,binding,5)
   quad((-2.12,4.27,-.84),(-2.12,3.88,-.84),(-2.88,3.84,-.96),(-2.68,4.23,-.96),stripe)
  else:
   band(0,1.30 if k==4 else 1.49,0,L,.64 if k==4 else .744,W*.5-.329,dull,binding)
   flush("Belt%d%d"%(t,k))
   bevel(-.08,0,.5,1.34,L*.886,W*.59,L,W*.784,.34,dull)
   bevel(-.08,0,1.285,H,L+.02,W*.853,L*.835,W*.746,.25 if t else .46,col,-.18)
   bevel(-.51,0,H-.03,H+.053,L*.64,W*.736,L*.64,W*.736,.15,tone(col,1.07))
   for side in [-1,1]:
    box(-.1,1.32 if k==4 else 1.507,side*(W*.5-.27),L+.07,.11,.786,col)
    box(-2.13,H+.08,side*.72,1.041,.24,.536,dull)
    for j in range(5):box(-2.52+j*.198,H+.323,side*.72,.073,.023,.47,tone('414941'))
    for i in range(4 if k==5 else 2):
     x=-L*.5+.771+i*1.22
     box(x,H-.524,side*(W*.5-.21),1.196,.34,.47,tone(col,1.11 if i%2 else .96))
     for bx in [-.36,.36]:
      box(x+bx,H-.534,side*(W*.5-.21),.056,.37,.482,dull)
    if k==5:
     for i in range(5):box(-2.41+i*1.15,.921,side*(W*.5+.087),1.101,.57,.057,tone(col,.95 if i%2 else .87))
     box(-1.215,1.04,side*(W*.5+.121),.45,.17,.036,stripe)
   for i in range(6):box(-L*.453,H-.327,(-.5+i*.2)*1.44,.436,.091,.147,dull)
   box(L*.314,H+.02,0,.56,.11,1.69,dull)
   box(L*.327,H+.118,0,.21,.078,1.24,col)
  for side in [-1,1]:
   X=L*.46
   box(X,1.22,side*W*.327,.247,.228,.273,dull)
   box(X+.129,1.269,side*W*.327,.026,.148,.194,tone('ffdf99'))
   box(-L*.502,1.08,side*W*.26,.118,.139,.223,tone('b9774b'))
   box(L*.462,.848,side*.34,.165,.23,.131,trim)
  box(-L*.493,.825,0,.144,.192,.58,dark)
  flush('Vehicle%d%d'%(t,k))
  # Separate upper silhouette allows the unit to look around as its base moves.
  x0=[-.44,-.8,.22,.11][k-2]
  r=[.654,.747,1.043,1.234][k-2]
  h=[.62,.49,.856,1.05][k-2]
  deck=H+(.489 if k==3 else .096)
  rod((0,.0,0),(0,.14,0),r*.844,r*.835,dull,16)
  bevel(-.13,0,.11,h+.14,r*2.35,r*1.92,r*2.048,r*1.641,r*(.336 if t else .59),tone(col,1.08))
  if k!=3:
   bevel(r*.895,0,.261,h*.911,r*.57,r*.946,r*.521,r*.827,.102,dull)
   extension=[1.16,0,2.38,2.78][k-2]
   radius=[.065,0,.117,.143][k-2]
   Y=h*.572+.112
   rod((r,Y,0),(r+extension,Y,0),radius*1.11,radius,tone(col,1.088),9)
   rod((r+extension-.21,Y,0),(r+extension+.027,Y,0),radius*1.14,radius*1.14,dull,9)
   rod((r+extension+.026,Y,0),(r+extension+.032,Y,0),radius*.802,radius*.802,dark,9)
  else:
   rod((-.36,h,-.36),(-.42,h+1.18,-.36),.033,.02,binding)
  for side in [-1,1]:
   box(-.22,.28,side*r*.912,r*.819,h*.453,.069,dull)
   box(-.22,.317,side*r*.955,r*.688,h*.307,.047,stripe)
   box(-r*1.29,.21,side*r*.41,.301,h*.611,r*.681,tone('897755'))
   box(-r*1.29,.219,side*r*.41,.311,h*.633,.064,tone('4a4536'))
  rod((-.38*r,h+.14,.206*r),(-.38*r,h+.28,.206*r),.363*r,.34*r,dull,12)
  rod((-.38*r,h+.28,.206*r),(-.38*r,h+.312,.206*r),.283*r,.287*r,tone(col,1.28),12)
  for a in range(2):
   box(r*(.02+a*.258),h+.145,-.366*r,.087,.018,.455*r,white)
  box(.54*r,h+.14,.22*r,.286*r,.143,.371*r,dull)
  box(.54*r,h+.245,.22*r,.295*r,.063,.389*r,col)
  if k==5:
   # A raised silhouette, stowed tarps and a broad contrasting band.
   bevel(-.34,0,h+.277,h+.51,1.02,1.22,.96,1.12,.18,dull)
   rod((-.45,h+.5,.18),(-.45,h+.57,.18),.343,.311,col,9)
   for side in (-1,1):
    box(-.41,.664,side*r*.886,1.39,.166,.086,stripe)
    box(-.24,.398,side*r*.931,.095,.361,.081,white)
    for i in [0,1]:
     box(-1.49,.834,side*(.29+i*.346),.454,.294,.311,tone('a69568'))
  if k==2:
   rod((-.514,h+.131,.14),(-.847,h+.984,.179),.021,.015,dark,5)
  flush('Crown%d%d'%(t,k))
 # Small rolling hubs for both tracked models
 rod((0,0,-.08),(0,0,.07),.492,.492,tone('33332d'),12)
 rod((0,0,.07),(0,0,.089),.392,.38,col,12)
 rod((0,0,.09),(0,0,.125),.153,.125,dull,9)
 for j in range(5):
  x,y=.269*cos(j*pi*.4),.269*sin(j*pi*.4)
  rod((x,y,.089),(x,y,.105),.036,.036,trim,5)
 flush('Hub%d'%t)

blob=bytearray()
gl={'asset':{'version':'2.0','generator':'Orchard Forge'},'materials':[{'name':'Paint','doubleSided':True,'pbrMetallicRoughness':{'metallicFactor':0,'roughnessFactor':.91}}],'scenes':[{'nodes':[]}],'scene':0,'nodes':[],'meshes':[],'bufferViews':[],'accessors':[]}
def acc(arr,typ,norm=False):
 i=len(gl['bufferViews']);buf=arr.tobytes()
 gl['bufferViews'].append({'buffer':0,'byteOffset':len(blob),'byteLength':len(buf),'target':34962})
 blob.extend(buf)
 a={'bufferView':i,'componentType':5121 if norm else 5126,'count':int(len(arr)),'type':typ}
 if norm:a['normalized']=True
 else:a.update(min=arr.min(0).tolist(),max=arr.max(0).tolist())
 gl['accessors'].append(a)
 return i
for i,(name,p,co) in enumerate(pieces):
 n=np.cross(p[:,1]-p[:,0],p[:,2]-p[:,0]);n/=np.maximum(1e-8,np.linalg.norm(n,axis=1)[:,None])
 # Treat little clumps like softly rounded crowns.
 if name in ['Orchard','Meadow','Bocage']:
  if name=='Meadow':n[:,1]=1.
  else:n[:,1]=np.abs(n[:,1])+.35
  n/=np.maximum(1e-8,np.linalg.norm(n,axis=1)[:,None])
 co=np.c_[np.round((co.astype('f')/255)**2.12*255),np.full(len(co),255)].astype('B')
 attr={'POSITION':acc(p.reshape(-1,3),'VEC3'),'NORMAL':acc(n.repeat(3,0),'VEC3'),'COLOR_0':acc(co.repeat(3,0),'VEC4',True)}
 gl['meshes'].append({'name':name,'primitives':[{'attributes':attr,'material':0}]})
 gl['nodes'].append({'name':name,'mesh':i});gl['scenes'][0]['nodes'].append(i)
 print(name,len(p))
gl['buffers']=[{'byteLength':len(blob)}]
js=json.dumps(gl).encode();js+=b' '*(-len(js)%4)
(out/'vehicles.glb').write_bytes(struct.pack('<4s4I',b'glTF',2,28+len(js)+len(blob),len(js),0x4e4f534a)+js+struct.pack('<2I',len(blob),0x004e4942)+blob)
