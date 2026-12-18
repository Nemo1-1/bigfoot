# Loaded by build.py --opening, using the same palette, seats and running gear.
import json
from mathutils import Matrix

hinges = {
    'Hood': ((1.385,0,1.375),'Y',-64),
    'RearHatch': ((-2.82,0,1.936),'Y',101),
    'Tailgate': ((-2.81,0,.763),'Y',-90),
}
mounts = {
    'CarBattery':(1.73,.48,.98), 'DriveBelt':(2.30,0,.95),
    'SparkPlug':(1.99,-.21,1.106), 'MotorOil':(1.74,-.17,1.165),
    'IgnitionKey':(.665,.38,1.18), 'FuelCan':(-1.13,.986,1.15),
    'SteeringWheel':(.536,.473,1.246),
}

# Fixed chassis, side skins and wheel housings.
g='Body'
box(0,0,.655,5.52,1.43,.116,16)
box(1.247,0,1.018,.052,1.89,.67,10)
box(1.306,0,1.335,.117,1.91,.058,0)
box(2.699,0,.925,.14,1.91,.534,0,.026)
box(-1.013,0,1.139,.105,1.9,.838,0)
box(-1.883,0,1.934,1.723,1.87,.084,0,.038)
box(-1.877,0,.718,1.806,1.89,.062,0)
box(-2.72,0,.676,.15,1.934,.125,0)
for s in (-1,1):
    slab([(2.785,.48)]+arc(1.84,.53)+[(1.225,.46),(1.225,1.35),(2.69,1.224),(2.785,1.12)],s*.827,.286,0,.012)
    slab([(-.963,.46)]+arc(-1.83,.53)+[(-2.79,.46),(-2.79,1.35),(-.963,1.35)],s*.878,.184,0,.014)
    box(-1.887,s*.883,1.635,1.78,.101,.59,0,.019)
    box(-1.886,s*.942,1.346,1.79,.077,.048,1)
    box(-1.909,s*.824,1.626,1.49,.023,.42,4)
    box(-1.78,s*.807,1.626,.045,.019,.43,16)
    box(-1.83,s*.721,.877,1.078,.194,.319,10,.06)
    box(.135,s*.901,.6,2.19,.137,.222,0)
    box(.05,s*.973,.586,2.47,.047,.216,1)
    box(.13,s*.835,.699,2.19,.08,.043,10)
    for x,w1 in [(-.982,.047),(-.145,.038)]:
        box(x,s*.882,1.311,w1,.1,1.243,0)
        box(x,s*.818,1.399,w1,.029,1.068,11)
    slab([(.703,1.942),(.775,1.942),(1.344,1.332),(1.25,1.332)],s*.891,.091,0,.009)
    rod((1.251,s*.84,1.341),(.717,s*.84,1.938),.029,15)
    rod((.857,s*.791,1.66),(1.053,s*.791,1.456),.016,15)
    for x,z in [(.857,1.66),(1.053,1.456)]:rod((x,s*.791,z),(x,s*.858,z),.02,15)
    for x in [-.145,1.23]:
        for z in [.836,1.226]: rod((x,s*.989,z),(x,s*.957,z+.061),.017,3)
    rod((1.431,s*.706,1.297),(2.63,s*.706,1.195),.023,10)
    for x in [-2.56,-1.214]:
        box(x,s*.742,1.159,.102,.071,.079,3)
        rod((x,s*.70,1.136),(x,s*.70,1.196),.013,19)
    for name,x in [('Front',1.84),('Rear',-1.83)]:
        mounts[name+('Left' if s>0 else 'Right')]=(x,s*.924,.46)
# Filler cap and cargo liner.
rod((-1.135,.962,1.156),(-1.135,.989,1.156),.085,2,24)
rod((-1.135,.99,1.156),(-1.135,.996,1.156),.071,0,24)
g='Cargo'
box(-1.862,0,.762,1.586,1.56,.046,10)
for i in range(-7,8):box(-1.862,i*.098,.79,1.566,.049,.02,11,.008)
box(-1.08,0,1.347,.049,1.57,1.135,10)
for s in [-1,1]:
    box(-1.868,s*.795,1.148,1.576,.03,.394,11)
    box(-1.115,s*.532,1.326,.032,.077,1.03,16)
    box(-1.92,s*.708,1.87,1.647,.082,.061,10)
box(-1.17,0,1.875,.199,.386,.042,15)
box(-1.17,0,1.855,.157,.272,.026,6)
g='Tailgate'
box(-2.773,0,1.048,.079,1.55,.569,0,.021)
box(-2.72,0,1.058,.038,1.48,.484,10)
for i in range(-6,7):box(-2.7,i*.104,1.053,.021,.058,.422,11)
box(-2.776,0,1.328,.105,1.564,.04,1)
box(-2.817,0,1.193,.041,.329,.081,2)
box(-2.846,0,1.209,.022,.237,.021,5)
g='RearHatch'
for s in [-1,1]:
    box(-2.79,s*.787,1.636,.055,.083,.569,1)
    box(-2.813,s*.56,1.929,.061,.165,.059,2)
for z in [1.389,1.886]:box(-2.79,0,z,.062,1.629,.074,1)
box(-2.841,0,1.402,.054,.243,.043,3)
box(-2.817,0,1.909,.027,.345,.029,8)
g='GlassRearHatch'
box(-2.79,0,1.64,.013,1.526,.451,4,.004)

def doors(s):
    global g
    for front,lo,hi in [(False,-.939,-.176),(True,-.112,1.202)]:
        name=('FrontDoor' if front else 'RearDoor')+('L' if s>0 else 'R')
        hinges[name]=((hi,s*.968,1.023),'Z',-s*(64 if front else 70))
        g=name
        x=(lo+hi)/2
        width=hi-lo
        box(x,s*.942,1.041,width,.061,.612,0,.013)
        box(x,s*.886,1.036,width-.057,.064,.584,10,.019)
        box(x,s*.973,1.037,width,.018,.032,9)
        box(x,s*.907,1.35,width,.1,.028,2)
        end=.666 if front else hi-.018
        box((lo+end)/2,s*.902,1.897,end-lo,.062,.039,2)
        box(lo+.029,s*.902,1.626,.058,.065,.572,2)
        rod((end,s*.902,1.905),(hi-.016,s*.902,1.35),.022,2)
        box(lo+.171,s*.986,1.19,.185,.04,.055,2)
        box(lo+.171,s*1.01,1.201,.144,.021,.02,3)
        box(x,s*.849,1.17,width-.101,.025,.24,11)
        box(x-.065 if front else x,s*.814,1.06,width-(.45 if front else .24),.09,.074,10,.023)
        box(x,s*.81,.844,width-.187,.088,.115,2)
        box(x,s*.767,.847,width-.22,.018,.084,11)
        box(x+.14,s*.819,1.218,.186,.032,.088,16)
        box(x+.147,s*.798,1.226,.115,.021,.021,19,.006)
        for j in range(3):box(x+.088*j,s*.783,1.106,.053,.034,.018,2,.004)
        g='Glass'+name
        slab([(lo+.042,1.35),(lo+.042,1.905),(end,1.905),(hi-.016,1.35)],s*.902,.008,4)
    g='Body'
# Engine bay. Removable repair parts remain independent of the engine.
g='Engine'
box(1.956,0,.745,1.364,1.367,.112,16)
box(1.9,0,.924,.637,.416,.415,11,.055)
for s in [-1,1]:
    box(1.918,s*.229,1.025,.572,.147,.183,3,.031)
    for i in range(4):
        x=1.699+i*.144
        rod((x,s*.205,1.116),(x,s*.205,1.131),.036,16)
        rod((x,s*.285,1.012),(x+.056,s*.337,.847),.036,5)
        box(x,0,1.15,.064,.266,.065,11,.016)
    box(1.338,s*.433,1.025,.111,.401,.437,10)
    for z in [.976,1.036,1.096]:box(1.403,s*.435,z,.043,.266,.027,16)
    for x in [1.52,2.42]:
        rod((x,s*.587,.797),(x,s*.587,1.073),.065,3)
        rod((x,s*.587,1.073),(x,s*.587,1.098),.042,5)
box(2.57,0,.961,.105,1.168,.371,16)
for j in range(22):box(2.51,j*.05-.525,.963,.018,.019,.317,11,.005)
box(2.579,0,1.154,.118,1.192,.038,3)
rod((2.446,.358,1.157),(2.446,.358,1.183),.049,7)
box(1.751,.48,.849,.49,.361,.069,3)
box(1.751,.48,.888,.437,.321,.025,16)
box(1.77,-.498,.973,.398,.289,.265,10,.039)
for j in range(7):box(1.621+.05*j,-.499,1.111,.019,.213,.023,11)
box(2.253,-.516,.97,.3,.212,.247,15,.038)
rod((2.253,-.516,1.082),(2.253,-.516,1.126),.059,7)
for a,d in [((1.965,-.48,1.026),(2.069,-.376,1.164)),((2.069,-.376,1.164),(2.069,-.078,1.164)),((1.585,.249,.999),(1.462,.376,1.071)),((2.479,.377,1.033),(2.149,.314,1.077))]:
    rod(a,d,.048,16)
for y,z in [(-.217,.933),(0,1.063),(.217,.933)]:
    rod((2.153,y,z),(2.307,y,z),.092,16,20)
    rod((2.307,y,z),(2.321,y,z),.067,5,20)
    rod((2.321,y,z),(2.342,y,z),.023,10,8)
g="DriveBelt"
for a,d in [((-.261,1.011),(-.045,1.141)),((.045,1.141),(.261,1.011)),((-.218,.845),(.218,.845))]:
    rod((2.277,*a),(2.277,*d),.018,2)
g="CarBattery"
box(1.75,.476,1.011,.393,.283,.239,10,.023)
box(1.75,.476,1.136,.411,.295,.052,16)
for s in [-1,1]:
    rod((1.75+s*.141,.398,1.144),(1.75+s*.141,.398,1.189),.033,17 if s>0 else 5)
box(1.749,.5,1.167,.24,.026,.027,5)
g="SparkPlug"
for i in range(4):
    x=1.699+i*.144
    rod((x,-.205,1.129),(x,-.205,1.174),.018,6)
    rod((x,-.205,1.174),(x,-.205,1.201),.014,16)
g="OilCap"
rod((1.74,-.142,1.125),(1.74,-.142,1.185),.048,7,16)
box(1.74,-.142,1.194,.077,.019,.022,16)
g='Hood'
slab([(1.389,1.326),(2.677,1.206),(2.646,1.253),(1.392,1.378)],0,1.348,0,.015)
slab([(1.449,1.323),(2.615,1.214),(2.615,1.199),(1.449,1.308)],0,1.216,10)
for s in [-1,1]:
    rod((1.443,s*.543,1.316),(2.59,s*.543,1.205),.023,3)
    rod((1.513,s*.502,1.301),(2.46,s*.038,1.218),.017,11)
    box(1.412,s*.548,1.332,.069,.084,.047,2)
box(2.602,0,1.211,.043,.143,.036,5)
g='Body'

def rig():
    # Set real local origins, then parent the windows without moving them.
    for name,(point,axis,angle) in hinges.items():
        part=b.data.objects[name]
        part.data.transform(Matrix.Translation(part.location-Vector(point)))
        part.location=point
        window=b.data.objects.get('Glass'+name)
        if window:
            window.parent=part
            window.location-=Vector(point)
        part['OpenDegrees']=angle
    b.context.view_layer.update()
    b.ops.export_scene.gltf(filepath=os.path.abspath('PickupEscape.glb'), export_extras=True)
    # Normalized glTF axes relative to Body bounds, independent of Studio import scale.
    body=b.data.objects['Body']
    def relative(point):
        x,y,z=[(a-bb)/d for a,bb,d in zip(point,body.location,body.dimensions)]
        return [round(q,6) for q in (x,z,-y)]
    data={'hinges':{n:dict(offset=relative(p),axis='Y' if a=='Z' else '-Z',degrees=d)
        for n,(p,a,d) in hinges.items()},'mounts':{n:relative(p) for n,p in mounts.items()}}
    with open('PickupEscape.json','w') as f:json.dump(data,f,indent=2)

def preview(camera):
    S.cycles.samples=7
    S.view_settings.exposure=.38
    camera.data.lens=51
    def shot(name,p,target):
        camera.location=p
        camera.rotation_euler=(Vector(target)-Vector(p)).to_track_quat('-Z','Y').to_euler()
        S.render.filepath=os.path.abspath(name+'.png')
        b.ops.render.render(write_still=True)
    shot('EscapeClosed',(6.7,7.7,4.3),(0,0,1.06))
    for name,(_,axis,angle) in hinges.items():
        b.data.objects[name].rotation_euler['XYZ'.index(axis)]=radians(angle)
    shot('EscapeOpen',(7.4,7.6,5.4),(-.25,0,1.09))
    shot('EscapeCargo',(-7.86,-4.22,3.43),(-1,0,1.02))
    shot('EscapeEngine',(4.357,1.358,3.329),(1.88,0,1.267))
