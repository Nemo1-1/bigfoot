import bpy as b
import numpy as np
import os
from math import *
from mathutils import Vector
b.ops.wm.read_factory_settings(use_empty=True)
s=b.context.scene
src=b.data.images.load(os.path.abspath('reference.png'))
w,h=src.size
raw=np.array(src.pixels[:]).reshape(h,w,4)
lum=(raw[:,:,:3]@[.3,.6,.1])**.5
def blur(a):
    for axis in (0,1):
        a=(np.roll(a,1,axis)+2*a+np.roll(a,-1,axis))/4
    return a
# Leave the field between the wings unstruck on both faces.
row,col=np.mgrid[:h,:w]
dist=((abs(col-101)/17)**3+(abs(h-1-row-49)/26)**3)**(1/3)
field=np.clip((1.16-dist)/.28,0,1)
patina=np.random.default_rng(42).normal(size=(h,w))
bronze=lum.copy()
mask=dist<1.05
bronze[mask]=.44
for _ in range(500):
    bronze[mask]=blur(bronze)[mask]
bronze+=.052*blur(patina)+.061*blur(blur(blur(patina)))
lum=lum*(1-field)+bronze*field

def sample(a,x,y):
    X=np.clip(100+102*x,0,w-1.01)
    Y=np.clip(h-113+106*y,0,h-1.01)
    i,j=np.int32(X),np.int32(Y)
    u,v=X-i,Y-j
    return (a[j,i]*(1-u)+a[j,i+1]*u)*(1-v)+(a[j+1,i]*(1-u)+a[j+1,i+1]*u)*v

def metal(name,c,m,r):
    a=b.data.materials.new(name)
    a.use_nodes=True
    p=a.node_tree.nodes.get("Principled BSDF")
    for key,value in [('Base Color',(*c,1)),('Metallic',m),('Roughness',r)]:
        p.inputs[key].default_value=value
    return a
face=metal('Antique bronze',(.4,.2,.08),.65,.58)
rim=metal('Burnished edge',(.61,.362,.146),.8,.34)
side=metal('Aged edge',(.275,.125,.047),.68,.45)
tree=face.node_tree
shader=tree.nodes.get('Principled BSDF')
def texture(name,rgb,normal=False):
    im=b.data.images.new(name,width=512,height=512,alpha=False)
    if normal:im.colorspace_settings.name='Non-Color'
    pixels=np.ones((512,512,4),dtype=np.float32)
    pixels[:,:,:3]=np.clip(rgb,0,1)
    im.pixels.foreach_set(pixels.ravel())
    im.pack()
    node=tree.nodes.new('ShaderNodeTexImage')
    node.image=im
    output=node.outputs[0]
    if normal:
        nm=tree.nodes.new('ShaderNodeNormalMap')
        tree.links.new(output,nm.inputs['Color'])
        output=nm.outputs[0]
    tree.links.new(output,shader.inputs['Normal' if normal else 'Base Color'])
y,x=np.mgrid[-255.5:256,-255.5:256]/254
L=sample(lum+.48*(lum-blur(lum)),x,y)
t=np.clip((L-.09)*1.16,0,1)[:,:,None]**1.55
texture('Eagle',np.array([.068,.034,.024])+t*[.86,.72,.49]+t**4*[0,.11,.22])
dy,dx=np.gradient(sample(blur(lum),x,y))
normal=np.stack([-dx*6,-dy*6,np.ones_like(dx)],axis=2)
texture('Relief',.5+.5*normal/np.linalg.norm(normal,axis=2,keepdims=True),True)

def obj(name,v,f,m):
    d=b.data.meshes.new(name)
    d.from_pydata(v,[],f)
    for a in m:d.materials.append(a)
    o=b.data.objects.new(name,d)
    s.collection.objects.link(o)
    uv=d.uv_layers.new()
    for loop in d.loops:
        x,y,z=v[loop.vertex_index]
        uv.data[loop.index].uv=(.5+x*.496/.94,.5+y*.496/.94)
    return o
# Two outward-facing strikes, both legible when flipped.
n=64
height=blur(blur(lum))
v=[(0,0,.079+.016*sample(height,0,0))]
f=[]
for k in range(1,12):
    r=k/11
    for i in range(n):
        a=tau*i/n
        x,y=r*cos(a),r*sin(a)
        z=.079+.016*sample(height,x,y)*min(1,(1-r)*16)
        v.append((.94*x,.94*y,z))
        j=1+(k-1)*n+i
        l=1+(k-1)*n+(i+1)%n
        f.append((0,j,l) if k==1 else (j-n,j,l,l-n))
o=obj('Eagle',v,f,[face])
for p in o.data.polygons:p.use_smooth=True
back=o.copy()
s.collection.objects.link(back)
back.rotation_euler.x=pi
profile=[(.94,-.079),(.951,-.1),(.975,-.1),(.994,-.088),(1,-.068),
         (1,-.051),(.994,-.045),(.994,.045),(1,.051),(1,.068),
         (.994,.088),(.975,.1),(.951,.1),(.94,.079)]
v=[];f=[]
for j,(r,z) in enumerate(profile):
    for i in range(n):
        a=tau*i/n
        v.append((r*cos(a),r*sin(a),z))
        if j:
            k=(j-1)*n+i
            l=(j-1)*n+(i+1)%n
            f.append((k,l,l+n,k+n))
o=obj('Rim',v,f,[rim,side])
for p in o.data.polygons:p.material_index=int(p.index//n in (0,5,6,7,12))
b.ops.export_scene.gltf(filepath=os.path.abspath('EagleCoin.glb'))
s.world=b.data.worlds.new('Studio')
s.world.color=(.4,.46,.57)
def aim(o):
    o.rotation_euler=(-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size in [((-3,4,5),350,3),((4,-2,3),145,3),((0,4,0),130,2)]:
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
s.cycles.samples=16
s.render.resolution_x=s.render.resolution_y=600
s.view_settings.view_transform='Khronos PBR Neutral'
s.render.film_transparent=True
for name,pos in [('Front',(0,0,5)),('Angle',(3,-4,3.6))]:
    cam.location=pos
    aim(cam)
    if name=="Front":cam.rotation_euler=(0,0,0)
    s.render.filepath=__import__('os').path.abspath(name+'.png')
    b.ops.render.render(write_still=True)
