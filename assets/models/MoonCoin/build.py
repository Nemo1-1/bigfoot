import bpy as b
from math import *
from mathutils import Vector
b.ops.wm.read_factory_settings(use_empty=True)
s=b.context.scene
def mat(name,c,m=.65):
    a=b.data.materials.new(name)
    a.use_nodes=True
    p=a.node_tree.nodes.get("Principled BSDF")
    for key,value in [('Base Color',(*c,1)),('Metallic',m),('Roughness',.29)]:
        p.inputs[key].default_value=value
    return a
gold=mat('Sun gold',(1,.49,.042))
edge=mat('Polished gold',(1,.69,.17))

ice=[mat('Crystal '+str(i),c,.23) for i,c in enumerate([
    (.005,.39,.89),(.01,.65,1),(.23,.92,1),(.005,.41,.95)])]
def mesh(name,v,f,m):
    d=b.data.meshes.new(name)
    d.from_pydata(v,[],f)
    o=b.data.objects.new(name,d)
    s.collection.objects.link(o)
    for a in m:d.materials.append(a)
    return o
def xy(u,v,z):
    return ((u-v)/sqrt(2),(u+v)/sqrt(2),z)
# Turned rim with vertical fluting
n=240
profile=[(.89,-.096),(.91,-.115),(.966,-.115),(.991,-.098),(1,-.079),
         (1,-.064),(1,-.051),(1,.051),(1,.064),(1,.079),(.991,.098),
         (.966,.115),(.91,.115),(.89,.096)]
v=[]; f=[]; ids=[]
for j,(r,z) in enumerate(profile):
    for i in range(n):
        a=tau*(i//4+[0,.16,.32,.84][i%4])/60
        R=r-(.014 if j in (6,7) and i%4 in (0,1) else 0)
        v.append((R*cos(a),R*sin(a),z))
        if j:
            k=(j-1)*n+i
            l=(j-1)*n+(i+1)%n
            f.append((k,l,l+n,k+n))
            ids.append(int(j in (1,3,4,10,11,13) or (j==7 and i%4==1)))
f.extend([tuple(reversed(range(n))),tuple(range(len(v)-n,len(v)))])
coin=mesh('MoonCoin',v,f,[gold,edge])
for p,i in zip(coin.data.polygons,ids):p.material_index=i

# Raised strokes, with sloped shoulders and pointed inner ends.
def stroke(name,sign,lower,upper):
    n=len(lower)
    verts=[xy(sign*u,sign*v,z) for poly,z in [(lower,.09),(upper,.142)] for u,v in poly]
    faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
    for i in range(n):
        j=(i+1)%n
        faces.append((i,j,j+n,i+n))
    o=mesh(name,verts,faces,[gold,edge])
    o.data.polygons[1].material_index=1

for sign in (1,-1):
    stroke('Claw',sign,
           [(-.819,.42),(.23,.42),(.407,.534),(-.732,.558)],
           [(-.777,.445),(.22,.445),(.331,.512),(-.719,.533)])
stroke('Band',1,
       [(-.92,-.058),(.92,-.058),(.92,.058),(-.92,.058)],
       [(-.894,-.033),(.894,-.033),(.894,.033),(-.894,.033)])
# Faceted crescent with a gold bezel
def crescent(name,r,w,base,h,materials):
    verts=[]; faces=[]; colors=[]
    N=12
    for i in range(N+1):
        t=pi*i/N
        y=-r*cos(t)
        outer=.235-1.19*r*sin(t)
        inner=.235-(1.19*r-w)*sin(t)**1.65
        for x,z in [(outer,.089),(outer,base),(.55*outer+.45*inner,base+h*sin(t)),(inner,base),(inner,.089)]:
            verts.append(xy(.8*x,.8*y,z))
        if i:
            for j in range(5):
                a=(i-1)*5+j
                d=(i-1)*5+(j+1)%5
                faces.extend([(a,d,d+5),(a,d+5,a+5)])
                colors.extend(([1,2] if j==1 else [0,3]) if len(materials)>1 else [0,0])
    o=mesh(name,verts,faces,materials)
    for p,c in zip(o.data.polygons,colors):p.material_index=c
    import bmesh
    bm=bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
    bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
    bm.to_mesh(o.data)
    bm.free()
crescent('Setting',.484,.29,.16,.01,[edge])
crescent('Lunar crystal',.452,.225,.179,.064,ice)
b.ops.export_scene.gltf(filepath=b.path.abspath('//MoonCoin.glb') if b.data.filepath else __import__('os').path.abspath('MoonCoin.glb'))
s.world=b.data.worlds.new('Studio')
s.world.color=(.4,.46,.57)
def aim(o):
    o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((-3,4,5),630,4),((4,-2,3),310,3),((0,4,0),220,2)]:
    b.ops.object.light_add(type='AREA',location=pos)
    light=b.context.object
    light.data.energy=power
    light.data.shape='DISK'
    light.data.size=size
    aim(light)
b.ops.object.camera_add()
cam=s.camera=b.context.object
cam.data.type='ORTHO'
cam.data.ortho_scale=2.36
s.render.engine='CYCLES'
s.cycles.samples=5
s.render.resolution_x=s.render.resolution_y=600
s.view_settings.view_transform='Khronos PBR Neutral'
s.render.film_transparent=True
for name,pos in [('Front',(0,0,5)),('Angle',(3,-4,3.6))]:
    cam.location=pos
    aim(cam)
    if name=="Front":cam.rotation_euler=(0,0,0)
    s.render.filepath=__import__('os').path.abspath(name+'.png')
    b.ops.render.render(write_still=True)
