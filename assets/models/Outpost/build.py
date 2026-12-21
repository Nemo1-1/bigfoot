"""Blender 5.2 background script. Dimensions in metres, Z up."""
from pathlib import Path
from math import sin, cos, radians, pi, atan2, hypot
import subprocess, tempfile, math, bpy, numpy as np
from mathutils import Vector
root = Path(__file__).resolve().parent
cli = Path.home()/'.codex/skills/sculta/sculta.exe'
lines = []
def emit(mat, shape, x=0,y=0,z=0,rx=0,ry=0,rz=0):
    code = f'{mat}_{len(lines)} = {shape}'
    if rx or ry or rz: code += f' | rot({rx},{ry},{rz})'
    if x or y or z: code += f' | move({x:.6f},{y:.6f},{z:.6f})'
    lines.append(code)
def box(m,w,d,h,x,y,z,b=0,**rot):
    emit(m,f'box({w},{d},{h})'+(f' | bevel(all,{b})' if b else ''),x,y,z,**rot)
def cyl(m,r,h,x,y,z,n=12,**rot):
    emit(m,f'cyl({r},{h},segs={n})',x,y,z,**rot)
def lathe(m,profile,x=0,n=20):
    emit(m,'revolve('+str(profile)+f',segs={n})',x)
def wire(m,points,r,n=8):
    emit(m,f'tube({points},r={r},segs={n})')
def lamp():
    box('iron',.35,.35,.045,0,0,.0225,.009)
    for x in [-.131,.131]:
        for y in [-.131,.131]:
            cyl('steel',.026,.009,x,y,.049)
            cyl('iron',.019,.021,x,y,.063,6)
    lathe('teal',[(.146,.042),(.146,.082),(.122,.102),(.109,.31),(.088,.36),(.088,.39),(.075,.398)]+[(.074,round(.398+i*.417,4)) for i in range(1,7)],n=16)
    for z,r in [(.1,.127),(.34,.104),(.392,.09),(.48,.079),(.98,.079),(2.68,.082),(2.86,.082)]:
        cyl('iron',r,.027,0,0,z,16)
    for z in [.54,.616,2.55]:
        cyl('ochre',.076,.046,0,0,z,16)
    box('iron',.174,.096,.245,0,-.094,.855,.014)
    box('teal',.181,.027,.246,0,-.148,.855,.009)
    for x in [-.069,.069]:
        for z in [.755,.955]: cyl('steel',.008,.008,x,-.164,z,6,rx=90)
    box('bolt',.115,.005,.116,0,-.163,.855)
    wire('iron',[(0,-.109,.74),(0,-.109,.693),(0,-.07,.665)],.012)
    # Rolled swan neck, welded diagonal and external supply lead
    arc=[(.16-.16*cos(i*pi/12),0,2.91+.16*sin(i*pi/12)) for i in range(7)]
    arc += [(.58+.14*sin(i*pi/12),0,2.93+.14*cos(i*pi/12)) for i in range(7)]
    wire('teal',[(0,0,2.84)]+arc+[(.72,0,2.84)],.047,12)
    wire('iron',[(.05,.018,2.69),(.39,.018,3.05)],.022)
    wire('black',[(.048,0,2.81),(.22,-.038,2.748),(.368,-.03,2.739),(.51,0,2.76),(.671,0,2.84)],.009)
    for x in [.27,.5]: cyl('steel',.055,.045,x,0,3.07,12,ry=90)
    a=.72
    lathe('teal',[(.274,2.63),(.276,2.652),(.232,2.676),(.134,2.77),(.113,2.804),(.097,2.807),(.097,2.86),(.078,2.882),(.059,2.883),(.059,2.91)],a,24)
    for z,r,h,m in [(2.64,.283,.018,'ochre'),(2.622,.25,.014,'cream'),(2.838,.106,.015,'iron'),(2.878,.09,.013,'steel'),(2.607,.145,.025,'iron')]:
        cyl(m,r,h,a,0,z,24)
    lathe('glass',[(.059,2.346),(.094,2.372),(.115,2.428),(.12,2.59),(.112,2.61)],a)
    for i in range(8):
        u,v=cos(i*pi/4),sin(i*pi/4)
        wire('iron',[(a+r*u,r*v,z) for r,z in [(.138,2.608),(.133,2.418),(.103,2.354),(.044,2.323)]],.009,6)
    for r,z in [(.134,2.499),(.128,2.406)]:
        emit('iron',f'pipe({r+.009},{r-.006},.016,segs=24)',a,0,z)
    cyl('iron',.056,.021,a,0,2.32)
    cyl('steel',.022,.019,a,0,2.303,6)
def drum(paint):
    lathe(paint,[(.321,.008),(.337,.032),(.337,.282),(.346,.3),(.346,.324),(.337,.34),(.337,.61),(.346,.626),(.346,.65),(.337,.667),(.337,.916),(.32,.935)],n=32)
    for z in [.019,.932]:
        lathe('iron',[(.311,z-.018),(.343,z-.018),(.35,z-.01),(.35,z+.011),(.343,z+.018),(.311,z+.018),(.311,z-.018)],n=32)
    for z in [.312,.638]: cyl('steel',.349,.02,0,0,z,32)
    for z,h in [(.771,.074),(.833,.014),(.131,.017)]: cyl('cream' if paint=='red' else 'ochre',.3385,h,0,0,z,32)
    for r in [.258,.27]: emit('steel',f'pipe({r},{r-.006},.006,segs=32)',0,0,.937)
    for x,r in [(-.183,.058),(.204,.036)]:
        cyl('iron',r,.014,x,0,.941)
        cyl('steel',r*.82,.02,x,0,.949,8)
        cyl('black',r*.59,.003,x,0,.96)
        box('steel',r*.99,.012,.008,x,0,.962)
    box('hazard',.144,.015,.144,0,-.336,.475)
    for x in [-.067,.067]: box('iron',.009,.014,.14,x,-.333,.475)
def crate(long):
    w,d,h=(.96,.58,.49) if long else (.654,.61,.666)
    box('dark',w-.096,d-.096,h-.054,0,0,h/2)
    for i in range(5):
        for z in [.017,h-.017]:
            box('wood',w-.068,d/5-.016,.033,0,(i-2)*(d-.068)/5,z,.003)
    for side in [-1,1]:
        for i in range(5):
            box('wood',w-.066,.028,h/5-.004,0,side*(d/2-.049),(i-2)*h/5+h/2,.003)
            box('wood',.028,d-.066,h/5-.004,side*(w/2-.049),0,(i-2)*h/5+h/2,.003)
        for z in [.039,h-.039]:
            box('pine',w,.035,.078,0,side*(d/2-.0175),z,.004)
            box('pine',.035,d-.07,.078,side*(w/2-.0175),0,z,.004)
        for x in [-1,1]:
            box('pine',.076,.035,h-.156,x*(w/2-.038),side*(d/2-.0175),h/2,.004)
            box('pine',.035,.068,h-.156,x*(w/2-.0175),side*(d/2-.069),h/2,.004)
            for z in [.039,h-.039]:
                box('iron',.119,.008,.066,x*(w/2-.059),side*(d/2+.002),z,.002)
                box('iron',.008,.119,.066,x*(w/2+.002),side*(d/2-.059),z,.002)
                for t in [.026,.094]:
                    cyl('steel',.009,.008,x*(w/2-t),side*(d/2+.009),z,8,rx=90)
                    cyl('steel',.009,.008,x*(w/2+.009),side*(d/2-t),z,8,ry=90)
        if long:
            for x in [-.27,.27]:
                box('olive',.053,.042,h-.003,x,side*(d/2-.016),h/2-.0015,.004)
                box('iron',.066,.018,.088,x,side*(d/2+.009),h-.095,.004)
                box('steel',.038,.025,.068,x,side*(d/2+.02),h-.088,.004)
        else:
            a,b=w-.197,h-.201
            box('pine',hypot(a,b),.033,.061,0,side*(d/2-.018),h/2,.004,ry=-side*math.degrees(atan2(b,a)))
        box('arrows',.118,.005,.108,(0 if long else -side*.148),side*(d/2-.035),h/2+(0 if long else .092))
        box('iron',.012,.212,.08,side*(w/2-.031),0,h*.615,.003)
        wire('steel',[(side*(w/2+u),v,h*.615+t) for u,v,t in [(-.028,-.078,0),(.009,-.078,0),(.021,-.061,-.039),(.021,.061,-.039),(.009,.078,0),(-.028,.078,0)]],.009)
        for y in [-.078,.078]:
            cyl('steel',.015,.015,side*(w/2-.024),y,h*.615,8,ry=90)
        box('olive' if long else 'pine',.053 if long else .074,d+.005 if long else d-.067,.018,side*(.27 if long else .239),0,h-.006,.003)

def geometry(name,fn):
    lines.clear()
    fn()
    src=root/(name+'.sculta')
    src.write_text('\n'.join(lines)+'\n')
    with tempfile.TemporaryDirectory() as folder:
        path=Path(folder)/'model.obj'
        result=subprocess.run([str(cli),'eval','--strict','--scene','--out',str(path),str(src)],capture_output=True,text=True)
        if result.returncode: raise ValueError((result.stderr+result.stdout)[:900])
        assert (result.stdout+result.stderr).count('WT=ok NM=0')==len(lines)
        return path.read_text().splitlines()
models={k:geometry(k,f) for k,f in [('YardLamp',lamp),('DrumOxide',lambda:drum('red')),('DrumBlue',lambda:drum('blue')),('PineCrate',lambda:crate(False)),('SupplyCase',lambda:crate(True))]}
print('verified solids')
palette=dict(iron='414548',steel='90918a',teal='355859',black='242328',ochre='e2a143',cream='ebd6a3',glass='ffdf98',red='ac4431',blue='36596a',pine='c6955d',wood='926842',dark='46342a',olive='4d6055',hazard='eee1ba',arrows='ebd4a6',bolt='fbb530')
def texture():
    rng=np.random.default_rng(104)
    size=256
    pixels=np.ones((1024,1024,4),np.float32)
    v,u=np.mgrid[:size,:size]/size
    def noise(nx,ny):
        a=rng.standard_normal((ny+1,nx+1))
        x,y=u*nx,v*ny
        i,j=x.astype(int),y.astype(int)
        x,y=x-i,y-j
        return (1-y)*(a[j,i]*(1-x)+a[j,i+1]*x)+y*(a[j+1,i]*(1-x)+a[j+1,i+1]*x)
    for i,(k,hexcolor) in enumerate(palette.items()):
        base=np.array(list(bytes.fromhex(hexcolor)))/255
        coarse=noise(6,6)
        grit=noise(100,100)
        fine=noise(256,256)
        wear=coarse*.46+noise(31,31)*.43+grit*.4+fine*.32
        shade=1+coarse*.058+grit*.048+fine*.033
        if k in ['pine','wood','dark']:
            line=v*46+noise(4,7)*.4+noise(11,16)*.1
            for x,y in [(.23,.65),(.78,.22)]:
                rad=((u-x)**2*45+(v-y)**2*185)
                line+=2.4*np.exp(-rad)
                shade-=.38*np.exp(-rad*11)
            shade+=noise(6,150)*.086+noise(2,23)*.067-.19*np.maximum(0,np.sin(line*6.28))**9
        rgb=shade[:,:,None]*base
        if k in ['iron','steel','teal','red','blue','ochre','cream','olive']:
            rgb[wear>1.26]*=.56
            rgb[wear>1.47]=[.44,.236,.128]
            rgb[wear<-1.49]=[.63,.56,.44]
            for j in range(35):
                x,y=rng.random(2)
                rgb[(abs(u-x)<rng.uniform(.005,.06))&(abs(v-y-.3*(u-x))<.002)]*=.66
        if k=='glass': rgb=base*(.82+.29*np.cos((v-.5)*3)[:,:,None])
        if k in ['bolt','hazard','arrows']:
            x,y=u-.5,v-.5
            if k=='bolt':
                mask=(abs(x)+abs(y)>.44)
                mask|=(y>-.035)&(y<.275)&(x>y*.48-.156)&(x<y*.38-.026)
                mask|=(y<.045)&(y>-.29)&(x<y*.68+.14)&(x>y*.23-.014)
                mask|=(abs(y)<.04)&(abs(x)<.118)
            if k=='arrows':
                t=abs(abs(x)-.181)
                mask=((t<.046)&(y>-.22)&(y<.18))|((y>.094)&(y<.305-t*1.44))|((abs(x)<.34)&(abs(y+.29)<.036))|(np.maximum(abs(x),abs(y))>.393)
            if k=='hazard':
                rgb[abs(x)+abs(y)<.45]=[.72,.18,.09]
                mask=((x*x+(y+.068)**2<.134**2)|((abs(x+.24*y)<.12-.43*y)&(y>-.06))) & ~((x*x+(y+.11)**2<.062**2))
                rgb[mask]=[1,.88,.61]
                mask=(abs(x)+abs(y)>.45)&(abs(x)+abs(y)<.472)
            rgb[mask]=[.115,.115,.102]
            rgb[wear>1.47]*=.59
        pixels[i//4*256:i//4*256+256,i%4*256:i%4*256+256,:3]=np.clip(rgb,0,1)
    img=bpy.data.images.new('FieldPaint',1024,1024)
    img.pixels.foreach_set(pixels.ravel())
    img.pack()
    mat=bpy.data.materials.new('FieldPaint')
    mat.use_nodes=True
    nodes=mat.node_tree.nodes
    sh=nodes.get('Principled BSDF')
    sh.inputs['Roughness'].default_value=.72
    tex=nodes.new('ShaderNodeTexImage')
    tex.image=img
    mat.node_tree.links.new(tex.outputs[0],sh.inputs[0])
    return mat
def unpack(name,data):
    verts=[]; parts={}
    for line in data:
        t=line.split()
        if not t: continue
        if t[0]=='o':
            key=t[1].split('_')[0]
            faces=[]
            parts[t[1]]=faces
        if t[0]=='v': verts.append(tuple(map(float,t[1:])))
        if t[0]=='f': faces.append([int(x.split('/')[0])-1 for x in t[1:]])
    for glass in [False,True]:
        points=[]; polygons=[]; coords=[]
        for j,(label,faces) in enumerate(parts.items()):
            key=label.split('_')[0]
            if (key=='glass')!=glass: continue
            idx=list(palette).index(key)
            indices=sorted(set(sum(faces,[])))
            lut={x:i+len(points) for i,x in enumerate(indices)}
            points.extend(verts[x] for x in indices)
            a=np.array([verts[x] for x in indices])
            center=(a.min(0)+a.max(0))*.5
            size=np.ptp(a,axis=0)
            ax=np.argmax(size)
            for f in faces:
                polygons.append([lut[x] for x in f])
                zmid=sum(verts[i][2] for i in f)/len(f)
                for n in f:
                    x,y,z=Vector(verts[n])-Vector(center)
                    if key in ['bolt','arrows','hazard']:
                        u,v=(x if center[1]<0 else -x)/size[0]*.94,z/size[2]*.94
                    elif key=='teal' and size[2]>2:
                        u=(x+.48*y)*2.38+.23*sin(9*zmid)
                        v=(verts[n][2]-zmid)*1.8*(-1 if int(zmid*2.4)%2 else 1)+.08*y+.08*cos(zmid*5)
                    elif key in ['wood','pine','dark']:
                        if ax==2: u,v=z,(x+y)
                        elif ax==1: u,v=y,x+z
                        else: u,v=x,y+z
                        if size[0]>.4 and size[2]>.4 and key=='pine':
                            angle=math.copysign(pi/4,center[1])
                            u,v=x*cos(angle)+z*sin(angle),-x*sin(angle)+z*cos(angle)+y
                        u=u*.9
                        v=v*.68+.19*sin(33*j)
                    else:
                        r=max(size)
                        u=(x+.53*y)*.57/r
                        v=(z+.42*y-.19*x)*.55/r
                    coords.extend(((idx%4+.5+max(-.478,min(.478,u)))/4,(idx//4+.5+max(-.478,min(.478,v)))/4))
        if not polygons: continue
        title='Glass' if glass else name
        mesh=bpy.data.meshes.new(title)
        mesh.from_pydata(points,[],polygons)
        mesh.update()
        assert not mesh.validate()
        mesh.uv_layers.new().data.foreach_set('uv',np.array(coords,np.float32))
        mesh.materials.append(mat)
        ob=bpy.data.objects.new(title,mesh)
        bpy.context.collection.objects.link(ob)
        ob.select_set(True)
        bpy.context.view_layer.objects.active=ob
bpy.ops.wm.read_factory_settings(use_empty=True)
mat=texture()
for name,data in models.items():
    bpy.ops.object.select_all(action='DESELECT')
    unpack(name,data)
    bpy.ops.export_scene.gltf(filepath=str(root/(name+'.glb')),use_selection=True,export_format='GLB',export_image_format='AUTO')
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.render.engine='CYCLES'
s.cycles.samples=8
s.cycles.use_denoising=True
s.render.resolution_percentage=100
s.world=bpy.data.worlds.new('Overcast')
s.world.color=(.53,.6,.68)
def load(name,x,y,z,angle):
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.import_scene.gltf(filepath=str(root/(name+'.glb')))
    for ob in bpy.context.selected_objects:
        assert ob.data.uv_layers and ob.data.materials
        image=next(n.image for n in ob.data.materials[0].node_tree.nodes if n.type=='TEX_IMAGE')
        assert tuple(image.size)==(1024,1024)
        print('CHECK',ob.name,tuple(round(v,3) for v in ob.dimensions),len(ob.data.loop_triangles))
        ob.location=(x,y,z)
        ob.rotation_euler.z=radians(angle)
load('YardLamp',-1.41,.47,0,-8)
load('DrumBlue',-.69,.18,0,-9)
load('DrumOxide',-.017,-.17,0,6)
load('PineCrate',.73,.29,0,-12)
load('PineCrate',.73,.29,.668,-19)
load('SupplyCase',1.09,-.49,0,7)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.001))
m=bpy.data.materials.new('Slate')
m.diffuse_color=(.104,.133,.144,1)
bpy.context.object.data.materials.append(m)
for loc,power,size,col in [((-3,-4,6),530,4,(1,.84,.66)),((2,3,4),650,3,(.81,.93,1)),((4,-2,2),160,3,(1,.91,.8))]:
    bpy.ops.object.light_add(type='AREA',location=loc)
    l=bpy.context.object
    l.data.energy=power;l.data.size=size;l.data.color=col
    l.rotation_euler=(Vector((0,0,1.1))-l.location).to_track_quat('-Z','Y').to_euler()
bpy.ops.object.camera_add()
cam=bpy.context.object
s.camera=cam
cam.data.type='ORTHO'
def render(title,center,eye,width,w,h):
    cam.location=Vector(center)+Vector(eye)
    cam.rotation_euler=(-Vector(eye)).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=width
    s.render.resolution_x=w;s.render.resolution_y=h
    s.render.filepath=str(root/(title+'.png'))
    bpy.ops.render.render(write_still=True)
render('Outpost',(0,0,1.42),(2,-9,3.1),4.23,1100,1000)
render('Cargo',(.25,0,.56),(3,-9,4.3),3.54,1400,960)
render('Fixture',(-1.07,.413,2.68),(3,-8,.9),1.44,1060,740)
