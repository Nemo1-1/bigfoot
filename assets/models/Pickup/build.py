import sys
opening="--opening" in sys.argv
cabin=opening or "--cabin" in sys.argv
import bpy as b, numpy as np, os
from math import *
from mathutils import Vector
os.chdir(os.path.dirname(__file__))
b.ops.wm.read_factory_settings(use_empty=True)
S=b.context.scene
# Paint and trim share a projected mud pattern.
rng=np.random.default_rng(21)
h,w=512,1536
z,x=np.mgrid[:h,:w]
x=x/w*6.4-3.2
z=z/h*2.6
def noise(k):
    a=rng.random((h//k+2,w//k+1))
    return np.array([np.interp(np.arange(w)/k,np.arange(a.shape[1]),r) for r in a])[np.arange(h)//k]*(1-(np.arange(h)%k/k)[:,None])+np.array([np.interp(np.arange(w)/k,np.arange(a.shape[1]),r) for r in a])[np.arange(h)//k+1]*(np.arange(h)%k/k)[:,None]
n=noise(1)
f=noise(32)*.35+noise(8)*.28+noise(3)*.22+n*.15
spray=np.maximum.reduce([np.exp(-((x-i+.48*z)/.59)**2) for i in (-1.83,1.84)])
d=.69+.48*spray-z+1.95*(f-.5)
mask=np.clip(d*11+.28,0,1)*.88+np.clip(d+0.43,0,1)*.12
mud=(.42+f*.6+n*.31)[:,:,None]*[114,85,57]
colors=['ad431b','27272a','151517','58524a','172631','928471','e6dcc1','e68728','a72013','813113']
if cabin:
    colors += ['353337','49474a','706b69','898481','a49e96','bdb29d','101317','d34525','87bca8','c7c9bf']
atlas=[]
fabric=[]
for i,c in enumerate(colors):
    a=np.array(list(bytes.fromhex(c)))*(1+(n[:,:,None]-.5)*.055)
    if i<4:
        a=a*(1-mask[:,:,None])+mud*mask[:,:,None]
    if i==4: a=a+np.clip((z[:,:,None]-1.3)*35,0,28)*[.65,.9,1]
    if i in (12,13,14):
        a *= 1 + .29*(n[:,:,None]-.5)
    if cabin and i in (12,13,14): fabric.append(a[:256])
    atlas.append(a if i<5 else a[:32])
A=np.round(np.vstack(atlas+fabric)/3)*3
H=len(A)
im=b.data.images.new('Trail',width=w,height=H,alpha=False)
im.pixels.foreach_set(np.dstack([A/255,np.ones((H,w))]).astype('f').ravel())
im.filepath_raw=os.path.abspath('CabinTrail.png' if cabin else 'Trail.png')
im.file_format='PNG'
if opening:
    im=b.data.images.load(os.path.abspath('PickupColor.png'))
else:
    im.save()
im.pack()
mat=b.data.materials.new('Trail')
mat.use_nodes=True
nt=mat.node_tree
tex=nt.nodes.new('ShaderNodeTexImage')
tex.image=im
bs=nt.nodes.get('Principled BSDF')
nt.links.new(tex.outputs[0],bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value=.49
groups={}
g='Body'
def mesh(v,faces,c,r=0):
    if cabin and g in ("SteeringWheel","Dash","Seats") and c==2: c=16
    if opening and g=='Dash': v=[(x,y*.87,z) for x,y,z in v]
    m=b.data.meshes.new(g)
    m.from_pydata(v,[],faces)
    m.update()
    o=b.data.objects.new(g,m)
    S.collection.objects.link(o)
    groups.setdefault(g,[]).append(o)
    m.materials.append(glass if g.startswith("Glass") else mat)
    uv=m.uv_layers.new()
    for face in m.polygons:
      for idx in face.loop_indices:
        l=m.loops[idx]
        x,y,z=v[l.vertex_index]
        if abs(face.normal.x)>.9 and abs(x)>2.69: x=y+.69
        uv.data[l.index].uv=(.5+x/6.4,((c+min(.98,max(.01,z/2.6)))*h if c<5 else 5*h+(c-5)*32+16)/H)
    if c in (12,13,14):
        for face in m.polygons:
            axis=max(range(3),key=lambda i:abs(face.normal[i]))
            for idx in face.loop_indices:
                pt=v[m.loops[idx].vertex_index]
                uv.data[idx].uv=(.5+pt[(axis+1)%3]/3,(H-768+(c-12)*256+128+119*(pt[(axis+2)%3]-(1.25 if axis==0 else 0)))/H)
    if r:
        mod=o.modifiers.new('Edges','BEVEL')
        mod.width=r
        mod.segments=1 if r<.02 else 2
        mod.limit_method='ANGLE'
def slab(p,y,t,c,r=0,slope=0):
    if sum(a*d-bb*cc for (a,bb),(cc,d) in zip(p,p[1:]+p[:1]))<0:p=p[::-1]
    n=len(p)
    mesh([(x,y+j*t/2-slope*(z-1.32),z) for j in (-1,1) for x,z in p],
         [list(range(n)),list(reversed(range(n,n*2)))]+[(i,i+n,(i+1)%n+n,(i+1)%n) for i in range(n)],c,r)
def box(x,y,z,a,d,e,c=1,r=.012):
    slab([(x+i*a/2,z+j*e/2) for i,j in [(-1,-1),(1,-1),(1,1),(-1,1)]],y,d,c,r)
def rod(a,d,r,c=1,k=12):
    a,d=Vector(a),Vector(d)
    u=(d-a).normalized()
    v=u.orthogonal().normalized()*r
    q=u.cross(v)
    mesh([tuple(p+v*cos(i*tau/k)+q*sin(i*tau/k)) for p in (a,d) for i in range(k)],
        [list(reversed(range(k))),list(range(k,2*k))]+[(i,(i+1)%k,(i+1)%k+k,i+k) for i in range(k)],c)
def arc(x,r,n=16):
    return [(x+r*cos(i*pi/n),.46+r*sin(i*pi/n)) for i in range(n+1)]
ax=[-1.83,1.84]
box(0,0,.52,5.46,1.42,.33,2,.055)
if cabin:
    exec(open("cabin.py").read())
else:
    slab([(2.79,.48)]+arc(ax[1],.53)+arc(ax[0],.53)+[(-2.79,.46),(-2.79,1.35),(1.22,1.35),(2.7,1.22),(2.79,1.12)],0,1.94,0,.036)
if opening:
    exec(open("opening.py").read())
else:
    box(-1.91,0,1.64,1.75,1.87,.66,0,.074)
    box(-1.9,0,1.35,1.8,1.966,.042,1)
if cabin:
    g="Body"
else:
    slab([(-.98,1.29),(-.91,1.98),(.72,1.98),(1.36,1.31)],0,1.84,0,.035)
box(-.07,0,1.977,1.78,1.84,.088,0,.04)
if not cabin: slab([(.77,1.92),(1.315,1.354),(1.328,1.36),(.785,1.928)],0,1.69,4,.005)
if not opening:
    slab([(1.3,1.34),(2.69,1.22),(2.59,1.278),(1.35,1.37)],0,1.32,0,.01)
    box(-2.79,0,1.656,.035,1.68,.47,4)
    box(-2.81,0,1.15,.04,.32,.075)
box(-2.79,0,.545,.18,2.02,.19,1,.04)
box(2.78,0,.57,.25,2.09,.24,1,.05)
box(2.79,0,.936,.07,1.22,.46,2,.03)
for j in range(5):box(2.836,0,.765+.08*j,.03,1.16,.028,3)
box(2.86,0,.945,.04,.19,.105,5)
for s in [-1,1]:
    for x in ax:
        for r,t,y,c in [(.522,.098,.978,1),(.518,.028,1.043,3)]:
            slab(arc(x,r)+arc(x,r+t)[::-1],s*y,.14 if c==1 else .022,c,.009)
        rod((x,0,.46),(x,s*.94,.46),.119,3)
        rod((x,s*.72,.46),(x,s*.81,.46),.19,5)
    box(-1.9,s*.938,1.662,1.49,.038,.425,2,.018)
    box(-1.9,s*.961,1.662,1.4,.014,.356,4)
    box(-1.78,s*.973,1.66,.038,.017,.38)
    if opening:
        doors(s)
    elif cabin:
        g="DoorL" if s>0 else "DoorR"
    else:
        for p in [[(-.875,1.36),(-.82,1.908),(-.175,1.908),(-.175,1.36)],[(-.112,1.36),(-.112,1.908),(.676,1.908),(1.192,1.36)]]:
            for j in range(2):
                slab([((x-p[0][0]-.32)*(1-.095*j)+p[0][0]+.32,1.634+(z-1.634)*(1-.13*j)) for x,z in p],s*(.927+j*.01),.017,2+2*j,.005)
    if not opening:
        for x in [-1,-.145,1.218]:box(x,s*.971,.925,.014,.01,.824,2,0)
        for x in [-.77,.043]:
            box(x,s*.986,1.19,.185,.04,.055,2)
            box(x,s*1.01,1.201,.144,.021,.02,3)
        box(0,s*.973,.586,2.51,.047,.216)
        box(.05,s*.973,1.037,2.59,.016,.031,9)
        if cabin: g="Body"
    rod((-1.16,s*1.037,.393),(1.17,s*1.037,.393),.059,3)
    for x in [-.84,.82]:box(x,s*.92,.404,.11,.3,.08)
    if opening: g="FrontDoor"+("L" if s>0 else "R")
    rod((.97,s*.91,1.365),(.94,s*1.151,1.48),.031)
    box(.936,s*1.14,1.49,.135,.23,.17,1,.046)
    box(.867,s*1.145,1.49,.012,.18,.125,5)
    if opening: g='Body'
    rod((1.29,s*.73,1.39),(1.215,s*.11,1.475),.012)
    box(-2.772,s*.874,.937,.099,.177,.41,8)
    box(-2.784,s*.877,.97,.097,.182,.07,6)
    box(2.771,s*.777,.958,.095,.398,.27,2,.03)
    box(2.821,s*.73,.982,.026,.232,.156,6)
    box(2.82,s*.918,.978,.03,.099,.167,7)
    box(2.927,s*.506,.83,.125,.08,.815,1,.026)
    rod((2.921,s*.51,1.164),(2.87,s*.946,1.125),.036)
    rod((2.87,s*.946,1.125),(2.855,s*1.006,.69),.036)
    for x in [-2.47,-1.36,-.7,.395]:
        if cabin and x>-.9: box(x,s*.71,2.063,.105,.09,.098)
        else: box(x,s*.71,2.046,.105,.09,.155)
    for z in [2.117,2.25]:rod((-2.68,s*.793,z),(.589,s*.793,z),.024)
    for j in range(7):box(-2.63+j*.53,s*.793,2.18,.037,.038,.149)
    for y in [.102,.303]:
        rod((2.83,y*s,.837),(2.952,y*s,.837),.089,1)
        rod((2.95,y*s,.837),(2.96,y*s,.837),.069,6)
for j in range(12):box(-2.64+j*.29,0,2.112,.068,1.61,.037)
for x in [-2.663,.58]:rod((x,-.8,2.25),(x,.8,2.25),.023)
for z in [.69,1.215]:rod((2.929,-.52,z),(2.929,.52,z),.044)
box(2.916,0,.527,.05,.422,.115,5)
# Perforated rims generated by Sculta
lines=open('rim.obj').readlines()
rv=[list(map(float,l.split()[1:])) for l in lines if l.startswith('v ')]
rf=[tuple(int(v.split('/')[0])-1 for v in l.split()[1:]) for l in lines if l.startswith('f ')]
for x in ax:
    for s in [-1,1]:
        g=('Front' if x>0 else 'Rear')+('Left' if s>0 else 'Right')
        y=.924*s
        rod((x,y-.14,.46),(x,y+.14,.46),.43,2,36)
        for i in range(36):
            a=tau*i/36
            def pt(r,t):return (x+r*cos(a+t),.46+r*sin(a+t))
            for j in [-1,1]:
                slab([pt(r,t+.022*j) for r,t in [(.416,-.066),(.46,-.066),(.46,.066),(.416,.066)]],y+j*.078,.148,1 if i%5 else 3,0)
        for r,t,c in [(.383,.146,1),(.349,.152,2),(.246,.159,5),(.223,.164,2),(.097,.209,3),(.065,.226,5)]:
            rod((x,y,.46),(x,y+s*t,.46),r,c,32)
        mesh([(x+a,y+s*.175-c,.46+bb) for a,bb,c in rv],rf,5)
        for i in range(6):
            a=i*pi/3
            rod(*[(x+.112*cos(a),y+s*t,.46+.112*sin(a)) for t in [.19,.216]],.014,3,6)
for name,obs in groups.items():
    b.ops.object.select_all(action='DESELECT')
    for o in obs:o.select_set(True)
    b.context.view_layer.objects.active=obs[0]
    b.ops.object.convert(target='MESH')
    if len(obs)>1: b.ops.object.join()
    o=b.context.object
    o.name=name
    b.ops.object.origin_set(type='ORIGIN_GEOMETRY',center='BOUNDS')
    print(name,sum(len(p.vertices)-2 for p in o.data.polygons))
if opening:
    rig()
else:
    b.ops.export_scene.gltf(filepath=os.path.abspath('PickupInterior.glb' if cabin else 'Pickup.glb'))
S.world=b.data.worlds.new('Day')
S.world.color=(.44,.49,.58)
S.render.engine='CYCLES'
S.cycles.samples=5
S.render.resolution_x=1080
S.render.resolution_y=646
S.render.resolution_percentage=100
b.ops.mesh.primitive_plane_add(size=200)
ground=b.data.materials.new('Floor')
ground.diffuse_color=(.155,.177,.19,1)
b.context.object.data.materials.append(ground)
for p,e in [((3,4,6),650),((-4,-3,5),870)]:
    b.ops.object.light_add(type='AREA',location=p)
    o=b.context.object
    o.data.energy=e
    o.data.shape='DISK'
    o.data.size=4
    o.rotation_euler=(-Vector(p)).to_track_quat('-Z','Y').to_euler()
b.ops.object.camera_add()
S.camera=o=b.context.object
o.data.lens=55
if opening:
    if '--check' not in sys.argv: preview(o)
if cabin and not opening:
    o.data.lens=22
    o.data.clip_start=.015
    S.cycles.samples=16
    S.view_settings.exposure=1.15
    for name,p,target in [('Interior',(-.11,1.38,1.68),(.235,-.04,1.159)),('Cockpit',(-.095,.48,1.639),(.88,.26,1.21))]:
        b.data.objects['DoorL'].hide_render=name=='Interior'
        b.data.objects['Glass'].hide_render=True
        o.location=p
        o.rotation_euler=(Vector(target)-Vector(p)).to_track_quat('-Z','Y').to_euler()
        S.render.filepath=os.path.abspath(name+'.png')
        b.ops.render.render(write_still=True)
    b.data.objects['Glass'].hide_render=False
    o.data.lens=55
    S.view_settings.exposure=0
    S.cycles.samples=8
for name,p in [('Front',(7,8.3,4.1)),('Rear',(-6,-9,3.53))]:
    if opening: break
    if cabin and name=="Rear": continue
    if cabin: name="PickupInterior"
    o.location=p
    o.rotation_euler=(Vector((.1,0,1.01))-Vector(p)).to_track_quat('-Z','Y').to_euler()
    S.render.filepath=os.path.abspath(name+'.png')
    b.ops.render.render(write_still=True)
