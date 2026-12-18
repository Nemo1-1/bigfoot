import bpy as b, os, json, math
from mathutils.bvhtree import BVHTree
from mathutils import Vector
os.chdir(os.path.dirname(__file__))
b.ops.wm.read_factory_settings(use_empty=True)
b.ops.import_scene.gltf(filepath=os.path.abspath("PickupEscape.glb"))
parts=b.data.objects
spec=json.load(open("PickupEscape.json"))
hinges=spec['hinges']
def tree(o):
    return BVHTree.FromPolygons([o.matrix_world@p.co for p in o.data.vertices],[list(f.vertices) for f in o.data.polygons])
assert len(hinges)==7 and len(spec['mounts'])==11
for n,h in hinges.items():
    o=parts[n]
    if 'Door' in n or n=='RearHatch':assert parts["Glass"+n].parent==o
    xyz=(o.location-parts['Body'].location)
    x,y,z=[a/d for a,d in zip(xyz,parts['Body'].dimensions)]
    assert (Vector((x,z,-y))-Vector(h["offset"])).length<.0001
print("verified",len(parts),len(b.data.images))
fixed={o.name:tree(o) for o in parts if o.name not in hinges and not o.parent}

def moving(name):
    part=parts[name]
    return [tree(o) for o in [part,*part.children]]
for n,h in hinges.items():
    o=parts[n]
    o.rotation_mode='XYZ'
    others={p.name:tree(p) for k in hinges if k!=n for p in [parts[k], *parts[k].children]}
    for step in range(11):
        o.rotation_euler[2 if h['axis']=='Y' else 1]=math.radians(step*h['degrees']/10)
        b.context.view_layer.update()
        for t in moving(n):
            for k,v in {**fixed,**others}.items():
                assert not t.overlap(v), (n,step,k)
    o.rotation_euler=(0,0,0)
    b.context.view_layer.update()

for step in range(1,11):
    for n,h in hinges.items():
        parts[n].rotation_euler[2 if h['axis']=='Y' else 1]=math.radians(step*h['degrees']/10)
    b.context.view_layer.update()
    seen=[]
    for n in hinges:
        pieces=moving(n)
        assert not any(t.overlap(v) for t in pieces for v in seen), (n,step)
        seen.extend(pieces)
print("Opening sweep passed")
