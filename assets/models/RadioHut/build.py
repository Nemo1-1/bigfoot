import bpy as b, numpy as np, os, sys, random, json
from math import *
from mathutils import Vector as V, Matrix as M
os.chdir(os.path.dirname(__file__))
b.ops.wm.read_factory_settings(use_empty=True)
S=b.context.scene
rng=np.random.default_rng(87)
random.seed(44)
# One painted atlas with material swatches above a sheet of English instrument labels.
palette='89624c c1af91 464646 252a2b 131718 777971 d3c9af 9d3924 d79636 414e48 85765e 343c40 55656a a49474 d9ba7e 803626 7b5736 495d53 b3b6aa fde6ab 3f8981 693825 282c2f 5c5650 996e50 d9c8a4 686d60 c55329 273b34 49413b a0977f a33e2d'.split()
N=256
z,x=np.mgrid[:N,:N]/N
def noise(w,h):
 a=rng.random((h+2,w+2)); i=(x*w).astype(int); j=(z*h).astype(int)
 u=x*w-i; v=z*h-j
 return ((1-u)*a[j,i]+u*a[j,i+1])*(1-v)+((1-u)*a[j+1,i]+u*a[j+1,i+1])*v
A=np.zeros((2048,2048,4),'f'); A[:,:,3]=1
for i,c in enumerate(palette):
 base=np.array(list(bytes.fromhex(c)))
 grain=noise(256,256)-.5
 f=noise(5,7)*.4+noise(24,32)*.3+noise(76,78)*.3-.5
 tone=1+grain*.09+f*.24
 if i in [0,24,21,6]:
  tone+=grain*.26+noise(125,4)*.07-.06
  tone-=np.maximum(0,.18-z+f*.34)*1.4
 if i==16: tone+=.074*np.sin(z*166+noise(3,9)*9)+.13*noise(4,180)
 if i==23: tone+=.11*(np.maximum(np.cos(70*(x+z)),np.cos(70*(x-z)))>.92)
 tile=tone[:,:,None]*base
 if i in (0,1,2,5,7,9,11,12,24,27):
  dirt=np.clip((f+grain*.2-.315)*11,0,1)[:,:,None]
  tile=tile*(1-dirt)+dirt*[111,66,41]
 y0=1024+i//8*N; x0=i%8*N
 A[y0:y0+N,x0:x0+N,:3]=np.clip(tile/255,0,1)
labels=b.data.images.load(os.path.abspath('Labels.png'))
A[:1024,:1024]=np.array(labels.pixels[:]).reshape(1024,1024,4)
# Printed relief map, with a winding creek and a faded survey grid.
Y,X=np.mgrid[0:640,0:1024]/640
relief=np.sin(X*11+np.cos(Y*8))+np.sin(Y*8+X*4)+.4*np.cos(X*17-Y*16)+.17*np.sin(Y*25+X*17)
paper=np.array([218,202,162])+rng.normal(0,5,(640,1024,1))
paper-=np.maximum(relief,0)[:,:,None]*[26,12,19]
paper[np.mod(relief,.315)<.045]*=[.63,.7,.63]
paper[(np.mod(X,.16)<.003)|(np.mod(Y,.16)<.003)]*=.73
paper[abs(X-.77-.12*np.sin(Y*7)-.03*np.cos(Y*14))<.013]=[69,115,129]
A[:640,1024:,:3]=paper/255
im=b.data.images.new('RelayPaint',width=2048,height=2048,alpha=False)
im.pixels.foreach_set(A.ravel())
im.filepath_raw=os.path.abspath('RelayPaint.png'); im.file_format='PNG'; im.save(); im.pack()
mat=b.data.materials.new('Relay steel'); mat.use_nodes=True
nt=mat.node_tree; tex=nt.nodes.new('ShaderNodeTexImage'); tex.image=im
bs=nt.nodes.get('Principled BSDF'); bs.inputs['Roughness'].default_value=.74
nt.links.new(tex.outputs[0],bs.inputs['Base Color'])
groups={}; pivots={}
def group(name,center=(0,0,0),ang=0):
 global g,T
 g=name; T=M.Translation(center)@M.Rotation(ang,4,'Z')
def mesh(v,f,c,r=0):
 verts,faces,uvs=groups.setdefault(g,([],[],[]))
 n=len(verts); v=[V(p) for p in v]
 verts.extend(T@p for p in v)
 for face in f:
  faces.append(tuple(n+i for i in face))
  if c==48:
   uvs.extend([(u/2048,q/2048) for u,q in [(1028,4),(2044,4),(2044,636),(1028,636)]])
   continue
  if c>=32:
   j=c-32; X=j%2*512; Y=896-j//2*128
   uvs.extend([((X+4+504*a)/2048,(Y+4+120*d)/2048) for a,d in [(0,0),(1,0),(1,1),(0,1)]])
   continue
  normal=(v[face[1]]-v[face[0]]).cross(v[face[2]]-v[face[0]])
  axis=max(range(3),key=lambda k:abs(normal[k]))
  h,w=[k for k in range(3) if k!=axis]
  a=[v[k][h] for k in face]; d=[v[k][w] for k in face]
  def span(vals):
   low=min(vals); gap=max(vals)-low
   scale=244/max(.55,gap)
   off=random.uniform(5,250-gap*scale)
   return [(off+(p-low)*scale)/2048 for p in vals]
  uvs.extend([(c%8/8+u,.5+c//8/8+q) for u,q in zip(span(a),span(d))])
def box(x,y,z,w,d,h,c,rot=0,axis='Z'):
 R=M.Rotation(rot,3,axis)
 pts=[V((x,y,z))+R@V((i*w/2,j*d/2,k*h/2)) for k in (-1,1) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]]
 mesh(pts,[(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],c)
def rod(a,d,r,c,n=10):
 a=V(a); d=V(d); u=(d-a).normalized(); p=u.orthogonal().normalized()*r; q=u.cross(p)
 mesh([s+p*cos(tau*i/n)+q*sin(tau*i/n) for s in (a,d) for i in range(n)],
 [list(reversed(range(n))),list(range(n,2*n))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)],c)
def wire(points,r,c,n=8):
 for a,d in zip(points,points[1:]):rod(a,d,r,c,n)
def dial(x,y,z,r,c,depth=.025,n=12):rod((x,y,z),(x,y-depth,z),r,c,n)
def label(i,x,y,z,w):
 a=w/2; h=w/8 if i!=16 else w*.31
 mesh([(x-a,y,z-h),(x+a,y,z-h),(x+a,y,z+h),(x-a,y,z+h)],[(0,1,2,3)],32+i)
def vent(x,y,z,w,h,num):
 box(x,y,z,w,.04,h,2)
 box(x,y-.023,z,w-.06,.02,h-.06,4)
 for k in range(num): box(x,y-.048,z-h/2+.056+(h-.11)*k/(num-1),w-.055,.066,.019,5,-.28,'X')
# Surface dimensions in metres. Bottom of each door is level with the floor.
W=4.8; D=6.4; H=3.08
group('Base')
box(0,0,-.15,4.98,6.57,.22,2)
box(0,0,-.044,4.83,6.43,.088,23)
for i in range(-2,3):box(0,i*1.04,.003,4.6,.014,.005,3)
for side in [-1,1]:
 box(0,side*3.39,-.132,1.9,.49,.126,5)
 box(0,side*3.59,-.067,1.85,.045,.008,8)
 box(0,side*3.75,-.214,2.04,.34,.126,2)
# Long walls, lined on the inside, with joints, cap strips and exposed fasteners.
for s in [-1,1]:
 group('East' if s==1 else 'West',(2.34*s,0,0),s*pi/2)
 for i in range(5):
  a=(i-2)*1.28
  box(a,0,H/2,1.272,.12,H,0 if i%2==0 else 24)
  box(a,.076,1.51,1.268,.032,3.02,6)
  box(a,.098,.49,1.266,.014,.96,26)
 for i in range(6):
  a=i*1.28-3.2
  box(a,-.064,1.54,.039,.026,3.08,13)
  box(a,.104,1.54,.039,.03,3.08,5)
  for j in range(7):dial(a,-.08,.18+.45*j,.009,2,.007,6)
 for zz in [.065,.99,2.94]:box(0,.116,zz,6.37,.048,.07,2)
 for zz in [.056,3.02]:box(0,-.074,zz,6.46,.046,.11,5)
 vent(1.8,-.095,2.35,1.04,.62,9)
 vent(-1.86,-.095,.61,.88,.54,8)
 for a in [-3.12,3.12]:box(a,-.088,1.53,.12,.045,3.06,5)
for back in [False,True]:
 name='Back' if back else 'Front'
 org=(0,3.14 if back else -3.14,0); ang=pi if back else 0
 group(name,org,ang)
 for s in (-1,1):
  box(s*1.565,0,1.54,1.43,.12,H,0)
  box(s*1.565,.071,1.54,1.43,.022,H,6)
  box(s*.806,-.01,1.18,.083,.227,2.36,1)
  box(s*.758,0,1.16,.014,.19,2.32,3)
  box(s*2.235,-.075,1.54,.107,.051,H,5)
  for k in range(9):dial(s*2.235,-.106,.12+k*.35,.013,2,.012,6)
 box(0,0,2.7,1.7,.12,.76,0)
 box(0,.071,2.7,1.7,.025,.76,6)
 box(0,0,2.36,1.69,.24,.105,1)
 box(0,-.074,3.02,4.59,.05,.102,5)
 box(0,.098,2.62,.67,.05,.193,28)
 # Rear-facing exit plate.
 old=T; T=T@M.Translation((0,.13,2.62))@M.Rotation(pi,4,'Z');label(5,0,0,0,.65); T=old
 if not back:
  box(-1.52,-.097,2.27,1.07,.058,.294,3);label(0,-1.52,-.129,2.27,1.05)
  box(1.52,-.089,2.56,1.03,.064,.51,13)
  for j in range(4):
   for z in (2.45,2.67):
    dial(1.19+.22*j,-.129,z,.083,3,.055); dial(1.19+.22*j,-.186,z,.062,4,.012)
  vent(1.52,-.093,.57,.75,.42,6)
  box(1.52,-.08,1.67,.52,.04,.15,1);label(1,1.52,-.103,1.67,.5)
 else: vent(-1.51,-.08,2.38,.93,.49,7)
 box(0,-.155,2.69,.65,.244,.085,3)
 box(0,-.145,2.617,.52,.14,.066,19)
 box(-.69,-.15,2.66,.168,.18,.198,7)
 for i in range(3):
  z=.28+i*.88
  rod((-.762,-.122,z-.084),(-.762,-.122,z+.084),.025,5)
 group(name+'Door',org,ang)
 pivots[g]=T@V((-.762,-.122,0))
 box(0,-.045,1.155,1.492,.108,2.286,1)
 for side in (-1,1):
  y=-.045+side*.061
  for a in [-.716,.716]:box(a,y,1.155,.036,.018,2.26,13)
  for z in [.048,2.265]:box(0,y,z,1.447,.018,.039,13)
  rod((.576,y,1.056),(.576,y+side*.074,1.056),.054,5)
  rod((.576,y+side*.077,1.056),(.394,y+side*.077,1.056),.022,3)
  box(0,y,.197,1.37,.016,.22,5)
 box(-.41,-.135,2.148,.4,.056,.086,5)
 dial(.576,-.109,.913,.034,2)
 if not back: label(4,0,-.102,1.67,.7)
group('Roof')
for s in (-1,1):
 box(s*1.21,0,3.195,2.456,6.68,.092,5,s*.092,'Y')
 for y in (-3.33,3.33):
  box(s*1.21,y,3.175,2.455,.05,.156,13,s*.092,'Y')
  for k in range(8):dial(s*(k+.45)*.305,y-.026,3.245-k*.028,.011,2,.008,6)
 for i in range(6):box(s*(.19+.411*i),0,3.347-i*.038,.035,6.64,.036,18)
 box(s*2.43,0,3.075,.072,6.67,.14,2)
box(0,0,3.36,.145,6.74,.084,13)
for y in (-3.19,3.19):
 mesh([(x,y+d,z) for d in [-.018,.018] for x,z in [(-2.33,3.034),(2.33,3.034),(0,3.28)]],[(0,1,2),(5,4,3),(0,3,4,1),(1,4,5,2),(2,5,3,0)],13)
box(0,0,3.02,4.61,6.2,.07,30)
for i in range(5):box(0,(i-2)*1.42,2.947,4.64,.083,.099,5)
# Short antenna socket and cable gland. The antenna is a future quest item.
group('AerialSocket')
for z,h,r,c in [(3.21,.13,.18,2),(3.33,.25,.089,5),(3.52,.26,.058,3),(3.655,.06,.079,8),(3.687,.01,.043,4)]:
 rod((1.64,1.65,z-h/2),(1.64,1.65,z+h/2),r,c,16)

# Engine bay. Local -Y faces the aisle.
group("Generator",(-1.6,-1.26,0),pi/2)
box(0,0,.135,1.84,.94,.134,3)
for s in (-1,1):
 for i in (-1,1):
  box(s*.724,i*.356,.068,.16,.14,.135,4)
  wire([(s*.855,i*.448,.17),(s*.855,i*.448,1.164),(s*.796,i*.448,1.234),(0,i*.448,1.234)],.041,3)
 rod((s*.786,-.45,1.23),(s*.786,.45,1.23),.043,3)
 for i in [-1,1]: box(s*.855,.45*i,.275,.117,.108,.134,8)
box(0,0,1.104,1.53,.814,.18,27)
box(0,0,.998,1.556,.83,.038,7)
for x in [-.53,.53]:box(x,0,1.202,.13,.716,.019,7)
rod((.296,-.15,1.191),(.296,-.15,1.265),.104,4,16)
rod((.296,-.15,1.26),(.296,-.15,1.276),.085,5,16)
label(6,.287,-.409,1.102,.383)
label(2,-.34,-.409,1.102,.532)
box(-.33,.042,.541,.726,.679,.664,2)
for k in range(7):box(-.36,.02,.714+.036*k,.55,.689,.016,5)
dial(-.35,-.239,.543,.347,27,.136,24)
dial(-.35,-.38,.543,.274,4,.018,24)
for k in range(18):
 a=k*tau/18
 box(-.35+.18*sin(a),-.409,.543+.18*cos(a),.026,.018,.176,7,a,'Y')
dial(-.35,-.41,.543,.108,7,.032)
dial(-.35,-.443,.543,.048,5,.018,6)
for k in range(8):
 a=k*pi/4;dial(-.35+.302*sin(a),-.377,.543+.302*cos(a),.013,18,.012,6)
rod((-.018,0,.516),(.715,0,.516),.297,11,16)
for i in range(7):rod((.044+i*.074,0,.516),(.067+i*.074,0,.516),.31,5,16)
box(.42,-.311,.7,.702,.217,.421,12)
box(.42,-.425,.7,.655,.022,.371,3)
for i in range(2):
 x=.228+i*.193;dial(x,-.445,.755,.079,5);dial(x,-.473,.755,.068,25)
 for k in range(9):
  a=(k-4)*.436
  box(x+.052*sin(a),-.501,.755+.052*cos(a),.004,.004,.014,7 if k>6 else 4,a,'Y')
 a=.59-i
 box(x+.02*sin(a),-.504,.755+.02*cos(a),.006,.007,.066,4,a,'Y')
 dial(x,-.505,.755,.009,3,.006)
 dial(x,-.443,.59,.049,4)
dial(.645,-.446,.731,.073,7,.05)
for i in range(3):dial(.55+.073*i,-.443,.59,.016,[8,20,7][i])
wire([(.67,-.22,.47),(.734,-.28,.29),(.61,-.45,.22),(.409,-.474,.248),(.249,-.459,.564)],.017,7)
wire([(-.44,.252,.8),(-.67,.322,.939),(-.944,.322,.94),(-1.025,.322,1.04),(-1.025,.322,2.14),(-1.025,.796,2.14)],.055,2,12)
rod((-1.025,.322,1.28),(-1.025,.322,1.84),.114,5)
for z in (1.34,1.78):rod((-1.025,.322,z),(-1.025,.322,z+.034),.122,3)
label(15,-1.025,.19,1.552,.208)
group('Exhaust',(-2.42,-2.285,0),-pi/2)
box(0,-.02,2.14,.4,.073,.41,2);dial(0,-.05,2.14,.111,3,.154)
rod((0,-.198,2.13),(0,-.198,2.72),.089,2)
rod((0,-.198,2.72),(0,-.198,2.76),.122,3)
group("Breaker",(-2.203,-1.08,0),pi/2)
box(0,-.13,1.997,.617,.241,.874,9)
box(0,-.26,1.997,.561,.033,.812,12)
box(0,-.29,2.122,.411,.04,.177,3)
for i in range(5):box(-.156+.078*i,-.333,2.121,.05,.061,.104,18 if i!=2 else 4)
label(7,0,-.283,2.343,.425)
label(1,0,-.283,1.751,.3)
for i in (-1,1):
 wire([(i*.18,-.105,2.38),(i*.18,-.105,2.51),(i*.29,-.105,2.62),(i*1.54,-.105,2.62)],.022,2)
 wire([(i*.17,-.09,1.575),(i*.17,-.09,1.45),(.46+i*.09,-.09,1.266),(.46+i*.09,-.09,.29)],.019,4)
group("Disconnect",(-2.203,-1.08,0),pi/2)
box(0,-.339,1.92,.142,.113,.082,7)
# Heavy equipment cabinets with recessed bays and grab handles.
for j in range(3):
 group("Locker"+str(j+1),(-1.836,.38+.883*j,0),pi/2)
 box(0,0,.1,.84,.741,.2,3)
 box(0,0,1.22,.864,.796,2.18,11)
 box(0,-.405,1.236,.807,.039,2.073,4)
 for z,h in [(1.505,1.478),(.498,.475)]:
  box(0,-.438,z,.762,.054,h,2 if j==1 else 11)
  for s in (-1,1):box(s*.342,-.476,z,.018,.025,h-.07,12)
  for k in (-1,1):dial(.306*k,-.468,z-h/2+.055,.014,5,.012,6)
 vent(0,-.479,1.93,.569,.39,6)
 vent(0,-.479,.51,.588,.282,4)
 label(j+8,0,-.47,1.536,.46)
 wire([(.224,-.484,1.34),(.224,-.57,1.34),(.224,-.57,1.042),(.224,-.484,1.042)],.019,5)
 dial(.224,-.47,.925,.026,8)
 for s in (-1,1): box(-.365,-.495,1.53+s*.53,.053,.057,.139,5)
 box(0,0,2.327,.874,.819,.046,5)
# Radio operator table, varnished wood and enamel.
desk=((1.681,.65,0),-pi/2)
group('Desk',*desk)
box(0,0,.858,2.61,1.078,.085,16)
box(0,0,.785,2.512,.935,.083,9)
for s in [-1,1]:
 for j in [-1,1]:
  box(s*1.163,j*.393,.399,.069,.066,.786,9)
  box(s*1.163,j*.393,.035,.084,.08,.067,4)
 box(s*1.163,0,.18,.063,.83,.063,9)
box(0,.394,.18,2.33,.065,.061,9)
for j in range(3):
 box(-.872,0,.649-.174*j,.553,.901,.164,17)
 box(-.872,-.467,.649-.174*j,.531,.038,.152,9)
 box(-.872,-.502,.649-.174*j,.172,.047,.033,5)
group('Radio',*desk)
box(-.121,.086,1.21,1.187,.631,.58,28)
for i in [-1,1]:
 for j in [-1,1]:box(-.121+i*.486,.086+j*.24,.911,.087,.073,.035,4)
box(-.121,-.243,1.21,1.124,.035,.514,3)
for x in [-.661,.418]:
 wire([(x,-.26,1.403),(x,-.35,1.403),(x,-.35,1.03),(x,-.26,1.03)],.014,5)
for i in range(8):box(-.158,.36-i*.053,1.503,.729,.023,.008,4)
box(-.23,-.269,1.306,.599,.032,.184,4)
label(3,-.23,-.289,1.308,.565)
for i in range(7):
 x=-.493+i*.079
 dial(x,-.272,1.105,.033,5,.046)
 box(x,-.321,1.118,.006,.008,.025,25)
dial(.208,-.266,1.213,.143,5,.035,24)
dial(.208,-.304,1.213,.122,4,.076,24)
box(.208,-.385,1.295,.014,.01,.058,14)
for i in range(3):dial(.115+i*.088,-.271,1.415,.016,[20,8,7][i])
dial(-.595,-.27,1.27,.032,5);dial(-.595,-.298,1.27,.023,4)
label(12,-.593,-.274,1.187,.102)
box(.847,.163,1.214,.534,.547,.621,11)
vent(.847,-.145,1.192,.443,.27,6)
label(14,.847,-.117,1.401,.365)
for i in range(4):dial(.703+i*.093,-.12,.988,.022,18)
wire([(.398,.283,1.193),(.56,.245,1.232),(.597,.204,1.32)],.018,4)
# Loose logbook, pencil, mug.
group('DeskProps',*desk)
box(-.971,-.106,.931,.384,.45,.055,29)
box(-.971,-.106,.961,.359,.438,.013,25)
box(-.971,-.106,.974,.389,.451,.013,16)
# Horizontal cover decal.
T=T@M.Translation((-.971,-.106,.982))@M.Rotation(-pi/2,4,'X')
label(13,0,0,0,.326)
group('DeskProps',*desk)
rod((-.785,-.39,.918),(-.556,-.417,.918),.012,8)
rod((-.95,.305,.91),(-.95,.305,1.114),.093,6,16)
rod((-.95,.305,1.112),(-.95,.305,1.117),.082,29,16)
wire([(-.86,.305,1.079),(-.795,.305,1.063),(-.795,.305,.971),(-.86,.305,.965)],.014,6)
for i in range(2):
 box(.85,-.347,.913+i*.018,.452,.27,.012,25,.06*i)
for j in range(6):box(.844,-.43+j*.028,.939,.32,.004,.003,30)
group('Chair',(0.62,.51,0),-1.79)
for s in (-1,1):
 wire([(s*.283,.31,.014),(s*.283,.24,.497),(s*.283,-.241,.497),(s*.283,-.31,.014)],.023,2)
 rod((s*.257,-.258,.44),(s*.257,-.363,1.087),.026,2)
box(0,0,.537,.655,.616,.114,29)
box(0,-.334,.967,.659,.086,.308,16,.118,'X')
for s in (-1,1):dial(.25*s,-.38,.972,.015,5)
# Map board with contour lines, plotted sites and pinned instructions.
group('DispatchBoard',*desk)
box(-.143,.516,1.995,1.693,.065,.826,16)
box(-.143,.476,1.995,1.621,.024,.752,10)
box(-.388,.451,2,.959,.016,.598,25)
label(16,-.388,.44,2,.949)
wire([(-.796,.43,1.855),(-.594,.43,2.078),(-.239,.43,1.976),(-.054,.43,2.214)],.008,7)
for x,z in [(-.796,1.855),(-.594,2.078),(-.239,1.976),(-.054,2.214)]:dial(x,.425,z,.018,7)
for i in range(2):
 box(.372,.443,1.824+i*.306,.35,.023,.231,6)
 for j in range(4):box(.366,.428,1.761+i*.306+j*.04,.259,.006,.008,10)
 dial(.37,.423,1.91+i*.306,.013,7)

# Switch and separate luminaires. No scripts or lights in the GLB.
group('SwitchPlate',(0,-3.14,0))
box(-1.096,.127,1.377,.166,.076,.245,3)
box(-1.096,.175,1.377,.134,.025,.2,1)
rod((-1.096,.13,1.47),(-1.096,.13,2.95),.017,5)
group('Switch')
box(-1.096,-2.936,1.38,.078,.054,.111,7,-.22,'X')
group('CeilingLamp')
box(0,0,2.838,.351,1.614,.126,3)
box(0,0,2.771,.31,1.564,.026,18)
for side in [-1,1]:rod((side*.069,-.744,2.735),(side*.069,.744,2.735),.032,19)
group('TaskLamp',*desk)
rod((1.131,.31,.909),(1.131,.31,.95),.112,3,16)
wire([(1.131,.31,.945),(1.24,.316,1.401),(1.079,.108,1.75),(.952,.084,1.75)],.019,9)
for x,y,z in [(1.24,.316,1.401),(1.079,.108,1.75)]:dial(x,y,z,.041,3,.046)
rod((.952,.084,1.731),(.952,.084,1.806),.051,3)
rod((.952,.084,1.626),(.952,.084,1.729),.133,17,16)
rod((.952,.084,1.618),(.952,.084,1.627),.119,19,16)
group('Conduit',*desk)
for i in range(2):
 wire([(-2.28,.449,2.002),(-2.28,.449,2.506+i*.069),(-2.146,.449,2.637+i*.069),(3.45,.449,2.637+i*.069)],.019,5)
for i in range(8):box(-2.058+i*.736,.444,2.669,.036,.088,.148,2)
wire([(-.415,.374,1.365),(-.936,.39,1.39),(-1.112,.39,1.623),(-1.112,.39,2.646)],.018,4)
for k in range(3):
 box(-1.104,.395,1.726+k*.389,.075,.068,.026,5)
group('FireBottle',(2.063,-1.833,0),-pi/2)
rod((0,0,.14),(0,0,.838),.133,31,16)
for z in [.171,.364,.781]:rod((0,0,z),(0,0,z+.033),.139,3,16)
rod((0,0,.838),(0,0,.958),.047,2)
box(.058,0,.949,.211,.053,.046,3)
box(0,-.13,.58,.164,.012,.224,25)
for i in range(5):box(0,-.14,.633-.026*i,.129,.006,.008,7)
wire([(0,0,.909),(-.17,0,.861),(-.198,0,.477)],.022,4)
box(0,.151,1.361,.481,.048,.154,7);label(11,0,.123,1.36,.457)
# Compile a single mesh per independently placeable asset.
parts=[]
for name,(verts,faces,uvs) in groups.items():
 me=b.data.meshes.new(name)
 pivot=pivots.get(name,(V(tuple(map(min,zip(*verts))))+V(tuple(map(max,zip(*verts)))))/2)
 me.from_pydata([v-pivot for v in verts],[],faces); me.update()
 uv=me.uv_layers.new();uv.data.foreach_set("uv",np.asarray(uvs,'f').ravel())
 me.materials.append(mat)
 o=b.data.objects.new(name,me); o.location=pivot; S.collection.objects.link(o)
 if name in pivots:o['OpenDegrees']=-105
 parts.append(o)
b.context.view_layer.update()
counts={o.name:sum(len(p.vertices)-2 for p in o.data.polygons) for o in parts}
print('BUDGET',sum(counts.values()),counts)
assert max(counts.values())<10000
b.context.preferences.filepaths.save_version=0
for screen in b.data.screens:
 for area in screen.areas:
  if area.type=='VIEW_3D':
   area.spaces.active.shading.color_type='TEXTURE'
   area.spaces.active.region_3d.view_location=(0,0,1.45)
   area.spaces.active.region_3d.view_distance=10
b.ops.wm.save_as_mainfile(filepath=os.path.abspath("Relay07.blend"),compress=True)
b.ops.export_scene.gltf(filepath=os.path.abspath('Relay07.glb'), export_extras=True,export_yup=True)
if '--verify' in sys.argv:
 b.ops.wm.read_factory_settings(use_empty=True)
 b.ops.import_scene.gltf(filepath=os.path.abspath('Relay07.glb'))
 scene=b.context.scene
 assert set(o.name for o in scene.objects)==set(groups)
 assert all(o.data.uv_layers and not o.data.validate() for o in scene.objects)
 for name,point in pivots.items():
  assert (scene.objects[name].location-point).length<.0001
 assert any(tuple(im.size)==(2048,2048) and im.packed_file for im in b.data.images)
 print("Checked GLB:",len(scene.objects),"meshes, embedded texture and both door pivots")
 sys.exit(0)
# The following preview stage is not exported.
def light(pos,target,power,size,tint):
 L=b.data.lights.new('Softbox','AREA'); L.energy=power; L.shape='DISK'; L.size=size; L.color=tint
 o=b.data.objects.new('Softbox',L);S.collection.objects.link(o);o.location=pos
 o.rotation_euler=(V(target)-V(pos)).to_track_quat('-Z','Y').to_euler()
 return o
S.world=b.data.worlds.new('Sky');S.world.use_nodes=True
S.world.node_tree.nodes.get('Background').inputs[0].default_value=(.28,.34,.42,1)
S.world.node_tree.nodes.get('Background').inputs[1].default_value=.62
light((-4,-7,9),(0,0,1.3),1510,5,(1,.83,.64))
light((4,3,7),(0,0,1),1060,4,(.75,.85,1))
inside=light((0,0,2.685),(0,0,0),94,1.45,(1,.865,.687))
task=light((1.75,-.3,1.602),(1.59,-.08,.9),6,.22,(1,.67,.32))
b.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.289))
floor=b.context.object; floor.name='PreviewFloor'
fm=b.data.materials.new('Stage');fm.diffuse_color=(.092,.112,.119,1);floor.data.materials.append(fm)
b.ops.object.camera_add(); cam=b.context.object;S.camera=cam
S.render.engine='CYCLES';S.cycles.samples=5;S.cycles.use_denoising=True
S.render.resolution_percentage=100;S.render.resolution_x=1280;S.render.resolution_y=880
S.view_settings.view_transform='AgX';S.view_settings.look='AgX - Medium High Contrast'
S.render.image_settings.file_format='PNG'
def shot(name,eye,target,lens):
 cam.location=eye;cam.rotation_euler=(V(target)-V(eye)).to_track_quat('-Z','Y').to_euler()
 cam.data.lens=lens;cam.data.clip_start=.025
 S.render.filepath=os.path.abspath(name+'.png')
 b.ops.render.render(write_still=True)
for n in ('FrontDoor','BackDoor'):b.data.objects[n].rotation_euler.z=radians(-105)
shot('Exterior',(7.6,-12.8,5.48),(0,-.27,1.41),50)
shot('Interior',(.045,-3.04,1.71),(-.06,.31,1.24),17)
shot('Radio',(-.61,1.67,1.765),(1.69,.69,1.312),29)
shot('Power',(.86,-.28,1.71),(-1.63,-1.28,1.17),24)
for name in ['Roof','AerialSocket','CeilingLamp']:b.data.objects[name].hide_render=True
inside.data.energy=14
shot('Plan',(.1,-4.35,12),(0,-.1,1),30)
