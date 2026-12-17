import bpy,math,random,json,struct
from mathutils import Vector,Matrix
from pathlib import Path
import numpy as np
root=Path(__file__).parent.resolve()
out=root/'Roblox';out.mkdir(exist_ok=True)
random.seed(71)
R=random.uniform
def reset(): bpy.ops.wm.read_factory_settings(use_empty=True)
def meshes():return [o for o in bpy.context.scene.objects if o.type=='MESH']
def shader(name,img):
 m=bpy.data.materials.new(name);m.use_nodes=True;m.use_backface_culling=False
 nt=m.node_tree;b=nt.nodes.get('Principled BSDF');b.inputs['Roughness'].default_value=.77
 n=nt.nodes.new('ShaderNodeTexImage');n.image=img;n.location.x=-500;nt.links.new(n.outputs[0],b.inputs[0]);return m
def atlas():
 N=768
 img=np.zeros((1024,N,4),dtype=np.float32);img[:]=[.059,.1,.044,1]
 yy,xx=np.mgrid[-25:26,-25:26]
 for i in range(4800):
  x=random.randrange(N);y=random.randrange(N);a=R(0,6.28);l=R(10,23)
  u=(xx*math.cos(a)+yy*math.sin(a))/l;v=(yy*math.cos(a)-xx*math.sin(a))/(l*R(.43,.69))
  mask=u*u+v*v*(1+.32*u)<1
  yi=(yy+y)%N;xi=(xx+x)%N
  dark=(u*u+v*v<1.4)
  img[yi[dark],xi[dark],:3]*=.62
  val=R(.58,1.4)*(.93+.16*u+.1*v+.15*(np.abs(v)<.053)-.23*(u*u+v*v))
  rgb=np.array([R(.156,.216),R(.279,.32),R(.086,.153)])
  img[yi[mask],xi[mask],:3]=val[mask,None]*rgb
 for j in range(6):
  v,u=np.mgrid[-1:1:256j,-1:1:128j]
  br=(.92+.22*v-.17*u*u+.19*(np.abs(u)<.023)+.06*np.cos(22*(v-abs(u)*.44)))*(.73+.107*j)
  img[N:,128*j:128*(j+1),:3]=br[:,:,None]*[.23,.369,.142]
 im=bpy.data.images.new('BoxwoodLeaves',N,1024);im.pixels.foreach_set(img.ravel());im.pack()
 return im
def shrub(o,dims,im):
 me=o.data;me.materials.clear();mat=shader('Boxwood',im);me.materials.append(mat)
 uv=me.uv_layers.new()
 for p in me.polygons:
  axis=max(range(3),key=lambda i:abs(p.normal[i]))
  for ix in p.loop_indices:
   co=me.vertices[me.loops[ix].vertex_index].co
   uv.data[ix].uv=(.5+(co[(axis+1)%3]-(dims[2]/2 if axis==1 else 0))/13,.375+(co[(axis+2)%3]- (dims[2]/2 if axis==0 else 0))/16)
 verts=[];faces=[];coords=[]
 x,y,z=dims
 for center,n,w,h in [((0,0,z-.21),(0,0,1),x,y),((0,y/2-.12,z/2),(0,1,0),x,z),((0,-y/2+.12,z/2),(0,-1,0),x,z),((x/2-.12,0,z/2),(1,0,0),y,z),((-x/2+.12,0,z/2),(-1,0,0),y,z)]:
  n=Vector(n);u=Vector((1,0,0)) if n.z else Vector((0,0,1)).cross(n);v=n.cross(u)
  for j in range(int(w*h*4.6)):
   origin=Vector(center)+u*R(-w/2+.22,w/2-.22)+v*R(-h/2+.23,h/2-.23)-n*.035
   a=R(0,6.28)
   for k in range(2):
    a+=R(1.7,3.4);along=u*math.cos(a)+v*math.sin(a);cross=n.cross(along)
    length=R(.185,.36);width=length*R(.23,.34);rise=R(.09,.222)
    idx=len(verts);tile=random.randrange(6)
    for t,s in [(0,0),(.42,-1),(.76,-.8),(1,0),(.76,.8),(.42,1),(.55,0)]:
     verts.append(origin+along*(length*t)+cross*(s*width)+n*(rise*t+.045*math.sin(t*math.pi)-.035*abs(s)))
     coords.append(((tile+.5+s*.46)/6,.76+.23*t))
    for b in range(6):faces.append((idx+b,idx+(b+1)%6,idx+6))
 mesh=bpy.data.meshes.new('LeafTips');mesh.from_pydata(verts,[],faces);mesh.materials.append(mat)
 tips=bpy.data.objects.new('Tips',mesh);bpy.context.collection.objects.link(tips)
 layer=mesh.uv_layers.new(name=uv.name)
 for i,l in enumerate(mesh.loops):layer.data[i].uv=coords[l.vertex_index]
def merge(obs):
 bpy.ops.object.select_all(action='DESELECT')
 for o in obs:o.select_set(True)
 bpy.context.view_layer.objects.active=obs[0]
 if len(obs)>1:bpy.ops.object.join()
 return obs[0]
dims={"Boxwood":[5.2,5.2,5.2],"Column":[4.4,4.4,10],"Border":[6.2,3,3.4]}
for key in ['Lantern','Twin',*dims]:
 reset();bpy.ops.import_scene.gltf(filepath=str(root/(key+'.glb')))
 for o in meshes():
  o.data=o.data.copy();mw=o.matrix_world.copy();o.parent=None;o.matrix_world=Matrix.Identity(4);o.data.transform(mw)
 print('RAW',key,[(o.name,list(o.dimensions)) for o in meshes() if 'Column' in o.name or 'Crown' in o.name])
 if key in dims:
  shrub(meshes()[0],dims[key],atlas());o=merge(meshes());o.name=o.data.name=key
 else:
  metal=merge([o for o in meshes() if 'Glass' not in o.name]);metal.name=metal.data.name=key+'Iron'
  for o in meshes():
   if o!=metal:o.data.name=o.name
 bpy.ops.object.select_all(action='DESELECT')
 if key in dims:
  lo=Vector(min(v.co[i] for v in o.data.vertices) for i in range(3));hi=Vector(max(v.co[i] for v in o.data.vertices) for i in range(3))
  o.data.transform(Matrix.Diagonal(Vector([dims[key][i]/(hi[i]-lo[i]) for i in range(3)]+[1]))@Matrix.Translation(Vector((-(hi.x+lo.x)/2,-(hi.y+lo.y)/2,-lo.z))))
 for o in meshes():o.select_set(True)
 bpy.ops.export_scene.gltf(filepath=str(out/(key+'.glb')),export_format='GLB',use_selection=True,export_animations=False)
 reset();bpy.ops.import_scene.gltf(filepath=str(out/(key+'.glb')))
 print('RESULT',key,[(o.name,len(o.data.loop_triangles),tuple(round(q,2) for q in o.dimensions)) for o in meshes()],len(bpy.data.images),flush=True)

