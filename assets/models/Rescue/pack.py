import bpy as b, os
from mathutils import Vector
b.ops.wm.read_factory_settings(use_empty=True)
b.ops.import_scene.gltf(filepath=os.path.abspath('raw.glb'))
s=b.context.scene
from collections import defaultdict
groups=defaultdict(list)
materials={}
for o in s.objects:
    if o.data.users>1: o.data=o.data.copy()
    key,shade,_=o.name.split('_')
    materials[shade]=o.active_material
    if shade=='Glass': key+='Glass'
    elif shade in ('Light','Blue','Red','Green'): key+=shade
    groups[key].append(o)
# Atlas with large gutters around each solid swatch
names=sorted(materials)
colors=[tuple(materials[m].node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value) for m in names]
tex=b.data.images.new('SAR_Paint',width=256,height=128,float_buffer=True)
tex.pixels=[c for y in range(128) for x in range(256) for c in colors[(y//32*8+x//32)%len(colors)]]
tex.filepath_raw=os.path.abspath('Paint.png')
tex.file_format='PNG'
tex.save()
atlas=b.data.materials.new('SAR_07')
atlas.use_nodes=True
tree=atlas.node_tree
node=tree.nodes.new('ShaderNodeTexImage')
node.image=b.data.images.load(tex.filepath_raw)
tree.links.new(node.outputs[0],tree.nodes.get('Principled BSDF').inputs['Base Color'])
pivots={'TailRotor':(-10,-.423,3.22),'MainRotor':(0,0,3.55),'Hook':(.93,-1.67,1.96)}
for key,objects in groups.items():
    b.ops.object.select_all(action='DESELECT')
    for o in objects: o.select_set(True)
    b.context.view_layer.objects.active=o=objects[0]
    if len(objects)>1:b.ops.object.join()
    o.name=key
    b.ops.object.transform_apply(location=True,rotation=True,scale=True)
    s.cursor.location=pivots.get(key,(0,0,0))
    b.ops.object.origin_set(type='ORIGIN_CURSOR')
    mesh=o.data
    mesh.name=key
    if not key.endswith(('Glass','Light','Blue','Red','Green')):
        uv=mesh.uv_layers.new()
        ids=[names.index(m.name.split('.')[0]) for m in mesh.materials]
        for f in mesh.polygons:
            idx=ids[f.material_index]
            for i in f.loop_indices: uv.data[i].uv=((idx%8+.5)/8,(idx//8+.5)/4)
        mesh.materials.clear()
        mesh.materials.append(atlas)
    assert len(mesh.loop_triangles)<20000
    print(key,len(mesh.loop_triangles))
b.ops.export_scene.gltf(filepath=os.path.abspath('Rescue.glb'),export_format='GLB')
b.ops.wm.read_factory_settings(use_empty=True)
b.ops.import_scene.gltf(filepath=os.path.abspath('Rescue.glb'))
s=b.context.scene
assert set(groups)==set(s.objects.keys())
for k,p in pivots.items(): assert (s.objects[k].location-Vector(p)).length<.0001
print('Verified',len(s.objects),sum(len(o.data.loop_triangles) for o in s.objects))


s.world=b.data.worlds.new('Clouds')
s.world.use_nodes=True
bg=s.world.node_tree.nodes.get('Background')
bg.inputs[0].default_value=(.44,.57,.7,1)
s.render.engine='CYCLES'
s.cycles.samples=12
s.cycles.max_bounces=5
s.render.resolution_percentage=100
s.view_settings.view_transform='AgX'
s.view_settings.look='AgX - Medium High Contrast'
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for p,power,color,size in [((2.25,0,1.679),13,(.66,.81,1),.576),((3,-6,10),1900,(1,.88,.74),7),((-4,4,7),2300,(.81,.91,1),5),((7,1,3),430,(1,1,1),4),((0,0,1.88),24,(1,.87,.69),1.6)]:
    b.ops.object.light_add(type='AREA',location=p)
    o=b.context.object
    o.data.energy=power
    o.data.color=color
    o.data.shape='DISK'
    o.data.size=size
    aim(o,(0,0,0))
def render(name,p,q,l,w,h):
    b.ops.object.camera_add(location=p)
    s.camera=b.context.object
    aim(s.camera,q)
    s.camera.data.lens=l
    s.camera.data.clip_start=.025
    s.render.resolution_x=w
    s.render.resolution_y=h
    s.render.filepath=os.path.abspath(name+'.png')
    b.ops.render.render(write_still=True)
render('Rescue',(12,-24,6),(-1.66,0,1.59),47,1584,715)
render('Boarding',(6,-8,2.4),(1,0,1.19),42,920,520)

render('Cabin',(.94,-1.964,1.332),(-.69,.36,1.037),20,1100,670)
render('Cockpit',(1.948,0,1.499),(2.785,0,1.012),12,880,536)

render('Check',(-5,14,-5),(-2,0,1),25,960,480)
