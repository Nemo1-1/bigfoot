import bpy,math
from mathutils import Vector,Matrix
from pathlib import Path
root=Path(__file__).parent.resolve()
out=root/'Roblox'
def reset():bpy.ops.wm.read_factory_settings(use_empty=True)
def mesh():return [o for o in bpy.context.scene.objects if o.type=='MESH']
def bounds():
 vs=[o.matrix_world@v.co for o in mesh() for v in o.data.vertices]
 return [Vector(f(v[i] for v in vs) for i in range(3)) for f in (min,max)]
sizes={'DriveBelt':1.36,'StarterCord':.86,'Fuse':.34,'Microphone':.78,'IgnitionKey':.38,'MasterKey':.43}
for k,size in sizes.items():
 reset()
 if k in ['Microphone','IgnitionKey','MasterKey']:
  src='Radio' if k=='Microphone' else 'Keys'
  bpy.ops.wm.open_mainfile(filepath=str(root.parent/'items'/src/(src+'.blend')),load_ui=False)
  for o in mesh():
   print('source',o.name)
   if not o.name.startswith({'Microphone':'microphone','IgnitionKey':'Key3','MasterKey':'Key2'}[k]):bpy.data.objects.remove(o,do_unlink=True)
 else:
  bpy.ops.import_scene.gltf(filepath=str(root/(k+'.glb')))
  im=bpy.data.images.new(k+'Paint',128,128)
  colors=[]
  for o in mesh():
   m=o.data.materials[0]; c=m.node_tree.nodes.get('Principled BSDF').inputs[0].default_value[:]
   if c not in colors:colors.append(c)
   uv=o.data.uv_layers.new()
   for l in uv.data:l.uv=((colors.index(c)+.5)/4,.5)
  im.pixels[:]=[q**(1/2.2) for y in range(128) for x in range(128) for q in colors[(x//32)%len(colors)]];im.pack()
  m=bpy.data.materials.new('Finish');m.use_nodes=True;nt=m.node_tree;n=nt.nodes.new('ShaderNodeTexImage');n.image=im;nt.links.new(n.outputs[0],nt.nodes.get('Principled BSDF').inputs[0])
  for o in mesh():o.data.materials.clear();o.data.materials.append(m)
 bpy.ops.object.select_all(action='DESELECT')
 for o in mesh():o.select_set(True)
 bpy.context.view_layer.objects.active=mesh()[0]
 if len(mesh())>1:bpy.ops.object.join()
 o=mesh()[0];o.name=o.data.name=k
 budget={'Microphone':1800,'IgnitionKey':1100,'MasterKey':620}.get(k,1800)
 if len(o.data.loop_triangles)>budget:
  mod=o.modifiers.new('LOD','DECIMATE');mod.ratio=budget/len(o.data.loop_triangles);mod.use_collapse_triangulate=True
  bpy.ops.object.modifier_apply(modifier=mod.name)
 lo,hi=bounds();o.data.transform(Matrix.Scale(size/max(hi-lo),4)@Matrix.Translation(-(lo+hi)/2)@o.matrix_world);o.matrix_world=Matrix.Identity(4)
 bpy.ops.export_scene.gltf(filepath=str(out/(k+'.glb')),export_format='GLB',use_selection=True,export_animations=False)
 reset();bpy.ops.import_scene.gltf(filepath=str(out/(k+'.glb')))
 lo,hi=bounds();print('VERIFY',k,len(mesh()[0].data.loop_triangles),tuple(round(q,3) for q in hi-lo),len(bpy.data.images),flush=True)
 assert abs(max(hi-lo)-size)<.002 and len(bpy.data.images)
reset()
s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=5;s.cycles.use_denoising=True;s.render.resolution_x=960;s.render.resolution_y=600;s.render.resolution_percentage=100
s.world=bpy.data.worlds.new("Sky");s.world.color=(.8,.84,.89)
for i,k in enumerate(sizes):
 bpy.ops.import_scene.gltf(filepath=str(out/(k+'.glb')))
 o=bpy.context.selected_objects[0];o.scale*=2.05/sizes[k];o.location=((i%3-1)*3,0,1.67-i//3*2.9)
 o.rotation_mode="XYZ";o.rotation_euler=({'DriveBelt':(1.05,.23,.2),'StarterCord':(.18,-.2,.2),'Fuse':(.15,.65,0),'Microphone':(.25,0,-.5),'MasterKey':(1.4,.56,0),'IgnitionKey':(1.4,.56,0)})[k]
 bpy.ops.object.text_add(location=(o.location.x,-1.2,o.location.z-1.27),rotation=(math.pi/2,0,0));t=bpy.context.object.data;t.body=k;t.align_x='CENTER';t.size=.2
bpy.ops.mesh.primitive_plane_add(size=50,location=(0,2,0),rotation=(math.pi/2,0,0));bg=bpy.context.object;m=bpy.data.materials.new("Slate");m.use_nodes=True;m.node_tree.nodes.get("Principled BSDF").inputs[0].default_value=(.023,.031,.038,1);bg.data.materials.append(m)
bpy.ops.object.light_add(type='AREA',location=(-3,-5,6));l=bpy.context.object;l.data.energy=670;l.data.size=5;l.rotation_euler=(-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(location=(0,-13,0),rotation=(math.pi/2,0,0));s.camera=bpy.context.object;s.camera.data.type='ORTHO';s.camera.data.ortho_scale=9.7
s.render.filepath=str(root/'Preview.png');bpy.ops.render.render(write_still=True)
