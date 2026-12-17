import bpy,math
from mathutils import Vector
from pathlib import Path
root=Path(__file__).parent.resolve()
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene;s.render.engine='CYCLES';s.cycles.samples=8;s.cycles.use_denoising=True;s.render.resolution_x=1240;s.render.resolution_y=900;s.render.resolution_percentage=100
s.world=bpy.data.worlds.new("Cloudy");s.world.color=(.65,.71,.8)
for k,x,y,r in [('Lantern',-8,1,.17),('Twin',6,2,-.16),('Boxwood',-4.6,-2,-.38),('Column',.18,1,.21),('Border',1.5,-4,.15)]:
 bpy.ops.object.select_all(action='DESELECT');bpy.ops.import_scene.gltf(filepath=str(root/'Roblox'/(k+'.glb')))
 for ob in bpy.context.selected_objects:
  ob.location=(x,y,0);ob.rotation_euler.z=r
  if 'Glass' in ob.name:
   p=ob.matrix_world.translation
bpy.ops.mesh.primitive_plane_add(size=400);plane=bpy.context.object
m=bpy.data.materials.new("Stone");m.diffuse_color=(.24,.26,.26,1);plane.data.materials.append(m)
for pos,power,size in [((-10,-9,21),4100,9),((6,6,18),4800,8),((9,-10,8),1300,7)]:
 bpy.ops.object.light_add(type="AREA",location=pos);l=bpy.context.object;l.data.energy=power;l.data.size=size;l.rotation_euler=(Vector((0,0,7))-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add(location=(-1,-45,20));cam=bpy.context.object;cam.rotation_euler=(Vector((-1,0,7))-cam.location).to_track_quat('-Z','Y').to_euler();s.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=26
s.render.filepath=str(root/'Estate.png');bpy.ops.render.render(write_still=True)
