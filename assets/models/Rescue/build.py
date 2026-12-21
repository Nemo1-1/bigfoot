"""Generate the SAR 07 Sculta assembly. Metres, +X forward, Z up."""
from math import *
import subprocess, pathlib
P=pathlib.Path
paint=dict(Ivory='e9eee9',Scarlet='df2032',Wine='961728',Gasket='172333',Carbon='0e1824',Iron='405263',Alu='a7b6ba',Steel='708693',Amber='ffae21',Orange='ff5919',Foam='273948',Liner='94a6aa',Glass='31617b',Light='fff5cc',Blue='38dafa',Green='28ef9d',Red='ff2222')
lines=[]
group='Airframe'
def part(m,shape,p=(0,0,0),r=(0,0,0)):
    c=tuple(round(i/255,4) for i in bytes.fromhex(paint[m]))
    opt=',alpha=0.46' if m=='Glass' else ',metallic=0.52' if m in ['Alu','Steel'] else f',emissive={c},emissive_strength=2' if m in ['Light','Blue','Green','Red'] else ''
    lines.append(f'{group}_{m}_{len(lines):04} = {shape} | rot{r} | move{p} | mat("{m}",color={c},roughness=0.34{opt})')
def box(m,p,d,b=0,r=(0,0,0),cut=''):
    part(m,f'box{d}'+(f' | bevel(all,{b})' if b else '')+cut,p,r)
def cyl(m,p,a,h,r=(0,0,0),n=12):
    part(m,f'cyl({a},{h},segs={n})',p,r)
def rod(m,a,b,w,n=8):
    x,y,z=[j-i for i,j in zip(a,b)]
    cyl(m,tuple((i+j)/2 for i,j in zip(a,b)),w,dist(a,b),(0,degrees(atan2(hypot(x,y),z)),degrees(atan2(y,x))),n)
def panel(m,rows,t=.042):
    part(m,f'sheet({rows},t={t})')
def side(m,pts,y,w):
    part(m,f'extrude2d({pts},{-w/2},{w/2})',(0,y,0),(90,0,0))
def label(m,s,h,p,k=-1):
    part(m,f'text3d("{s}",height={h},depth=0.008)',p,(90,0,0 if k<0 else 180))
def ring(m,p,w,h,d,b,hole=0):
    shape=f'box({w},{h},{d}) | bevel(vertical,{b},segs=3)'
    if hole: shape+=f' | cut(box({w-2*hole},{h-2*hole},{d+.2}) | bevel(vertical,{b-hole},segs=3))'
    part(m,shape,p,(90,0,0))
# Hull stations, from belly centre around the chine to the crown
def section(x,k,w,lo,hi):
    return [(x,k*y*w,lo+(hi-lo)*z) for y,z in [(0,0),(.64,.02),(.87,.076),(1,.19),(1,.81),(.92,.91),(.68,.98),(0,1)]]
for k in [-1,1]:
    hull=[section(x,k,w,l,h) for x,w,l,h in [(-4.45,.625,.54,1.96),(-3.65,.95,.12,2.18),(-2.36,1.27,-.31,2.36),(-2.24,1.27,-.31,2.36),(1.42,1.27,-.31,2.36),(2.46,1.21,-.24,2.29)]]
    for i,(a,b) in enumerate(zip(hull,hull[1:])):
        for j in range(7):
            if i>=3 and j==3: continue
            panel('Scarlet' if i in [2,3] else 'Ivory',[a[j:j+2],b[j:j+2]],.065)
    # Wraparound cockpit, raked windshield and radar nose
    sill=[(2.46,1.21,.27),(3.24,1.12,.39),(3.7,.88,.57),(3.95,.49,.68),(4.02,0,.71)]
    brow=[(2.46,1.21,1.809),(2.94,1.055,1.88),(3.14,.81,1.96),(3.29,.46,2.0),(3.33,0,2.01)]
    def mirror(row): return [(x,k*y,z) for x,y,z in row]
    A=mirror(sill); B=mirror(brow)
    C=[(x,y,.88 if i<2 else .94) for i,(x,y,z) in enumerate(A)]
    D=[(x-.18,y*.83,2.19+.055*i/4) for i,(x,y,z) in enumerate(B)]
    E=[(x+.49*(i/4),y*.94,.33+.17*i/4) for i,(x,y,z) in enumerate(A)]
    F=[(x,y*.76,-.08+.28*i/4) for i,(x,y,z) in enumerate(E)]
    F[0],E[0],A[0]=hull[-1][1:4]
    for i in range(4):
        for m,u,v in [('Ivory',A,C),('Glass',C,B),('Ivory',B,D),('Ivory',A,E),('Ivory',E,F)]:
            panel(m,[u[i:i+2],v[i:i+2]],.018 if m=='Glass' else .055)
        for u in [B,C]: rod('Gasket',u[i],u[i+1],.046)
        if i in [0,1,2]: rod('Gasket',C[i],B[i],.05)
        panel('Ivory',[D[i:i+2],[(2.43,y*.95,2.26) for x,y,z in D[i:i+2]]])
        panel('Ivory',[F[i:i+2],[(2.43,y,-.2) for x,y,z in F[i:i+2]]])
    rod('Ivory',C[-1],B[-1],.056)
    if k<0: part('Ivory','sphere(1,segs=24,rings=12) | scale(0.91,0.96,0.44)',(3.83,0,.526))
    rod('Carbon',(3.94,k*.36,.972),(3.56,k*.55,1.48),.018)
    rod('Carbon',(3.72,k*.30,1.31),(3.43,k*.69,1.61),.024)
    for x,w,z,h,m in [(1.95,1.04,1.02,1.69,'Ivory'),(-1.36,1.8,1.025,1.68,'Scarlet')]:
        ww=w-.22
        ring(m,(x,k*1.256,z),w,h,.087,.136)
        # replace solid panel with a window cut
        lines[-1]=lines[-1].replace(' | rot',f' | cut(box({ww},0.96,0.3,at=(0,{1.265-z},0)) | bevel(vertical,0.125,segs=3)) | rot')
        ring('Gasket',(x,k*1.26,1.265),ww+.06,1.02,.115,.16,.079)
        ring('Glass',(x,k*1.26,1.265),ww-.084,.88,.017,.094)
        box('Carbon',(x-.26,k*1.319,.66),(.21,.04,.045),.01)
    box('Ivory',(1.45,k*1.27,1.03),(.14,.13,1.77),.028)
    box('Wine',(-.46,k*1.27,1.03),(.12,.12,1.74),.025)
    label('Carbon','07',.24,(2.07,k*1.308,.484),k)
    for z in [.18,1.91]:
        box('Iron',(-.44,k*1.312,z),(3.77,.085,.074),.015)
        box('Alu',(-.44,k*1.36,z),(3.77,.02,.026))
    group='SlidingDoor' if k<0 else 'PortDoor'
    x=-1.38 if k<0 else .48
    ring('Scarlet',(x,k*1.399,1.045),1.91,1.75,.082,.12)
    for dx in [-.429,.429]:
        lines_index=next(i for i,l in enumerate(lines) if l.startswith(group+'_Scarlet'))
        lines[lines_index]=lines[lines_index].replace(' | rot',f' | cut(box(0.731,0.964,0.24,at=({dx},0.22,0)) | bevel(vertical,0.125,segs=3)) | rot')
        ring('Gasket',(x+dx,k*1.4,1.265),.79,1.025,.104,.15,.066)
        ring('Glass',(x+dx,k*1.4,1.265),.682,.93,.016,.12)
    label('Ivory','RESCUE',.198,(x,k*1.446,.485),k)
    box('Carbon',(x+.777,k*1.463,.51),(.066,.054,.25),.018)
    group='Airframe'
    for i in range(13):
        cyl('Steel',(-2.2+.29*i,k*1.294,.255),.016,.028,(90,0,0),6)
    for x in [-.47,1.37]:
        rod('Amber',(x,k*1.35,.64),(x,k*1.35,1.44),.028)
        for z in [.64,1.44]: rod('Iron',(x,k*1.35,z),(x,k*1.22,z),.033)
    box('Iron',(.46,k*1.48,.025),(1.92,.28,.08),.023)
    for i in range(12): box('Amber',(-.39+.155*i,k*1.625,.025),(.078,.012,.068),0,(0,22,0))
    for x in [-.33,1.24]: rod('Steel',(x,k*1.15,-.09),(x,k*1.52,.02),.038)

# Long tapered boom
def fair(m,stations,y=0):
    rows=[]
    for x,w,z,h in stations:
        rows.append((x,[(-z-a*h,b*w) for a,b in [(1,0),(.88,.64),(.59,.98),(-.59,.98),(-.88,.64),(-1,0),(-.88,-.64),(-.59,-.98),(.59,-.98),(.88,-.64)]]))
    part(m,f'loft({rows},segs=20)',(0,y,0),(0,90,0))
fair('Ivory',[(-9.33,.235,1.35,.285),(-8.38,.31,1.34,.39),(-4.33,.65,1.25,.74)])
fair('Scarlet',[(-9.97,.104,1.42,.14),(-9.42,.26,1.36,.32),(-8.55,.32,1.34,.407)])
side('Scarlet',[(-9.56,1.29),(-10.47,3.55),(-9.87,3.58),(-8.49,1.41)],0,.264)
side('Ivory',[(-10.47,3.54),(-10.57,3.81),(-10.01,3.81),(-9.86,3.54)],0,.27)
side('Wine',[(-9.56,1.37),(-9.39,.78),(-9.02,.8),(-8.78,1.32)],0,.17)
cyl('Red',(-10.31,0,3.85),.075,.1)
for k in [-1,1]:
    part('Carbon','text3d("SEARCH AND RESCUE",height=0.237,depth=0.014)',(-6.42,k*.483,1.309),(90,0,(0 if k<0 else 180)+k*4.8))
    label('Ivory','07',.266,(-9.65,k*.135,2.65),k)
    part('Ivory',f'extrude2d({[(-8.95,0),(-8.25,0),(-8.87,k*1.84),(-9.28,k*1.84)]},1.14,1.244)')
    box('Scarlet',(-9.07,k*1.85,1.22),(.47,.11,.21),.049)
    cyl('Green' if k<0 else 'Red',(-9.07,k*1.92,1.23),.049,.055,(90,0,0))
    # twin turboshaft pods
    fair('Scarlet',[(-2.7,.285,2.23,.27),(-2.12,.465,2.42,.49),(-1.55,.52,2.55,.524),(.42,.51,2.58,.47),(1.02,.39,2.46,.33),(1.36,.28,2.28,.15)],k*.66)
    cyl('Iron',(-2.62,k*.702,2.485),.291,.812,(0,108,0),20)
    cyl('Alu',(-2.964,k*.702,2.597),.309,.109,(0,108,0),20)
    cyl('Carbon',(-3.021,k*.702,2.616),.253,.015,(0,108,0),20)
    box('Wine',(-.63,k*1.151,2.556),(1.27,.083,.415),.04)
    box('Carbon',(-.63,k*1.199,2.556),(1.155,.028,.338),.013)
    for i in range(10): box('Iron',(-1.136+i*.111,k*1.22,2.556),(.042,.045,.31),.009,(0,18,0))
    cyl('Gasket',(.953,k*.652,2.605),.32,.156,(0,62,0),20)
    cyl('Carbon',(1.027,k*.652,2.645),.26,.025,(0,62,0),20)
    for i in range(-2,3): box('Steel',(1.044,k*.652+i*.081,2.652),(.024,.013,.47-abs(i)*.055),0,(0,-28,0))
    fair('Ivory',[(-2.99,.1,.18,.088),(-2.34,.321,.09,.321),(-1.81,.344,.046,.34),(-.82,.08,.022,.11)],k*1.126)
    for x,y,z,a in [(-2.05,1.15,-.406,.327),(3.03,.253,-.415,.241)]:
        rod('Steel',(x+.21,k*y,.086),(x,k*y,z),.072)
        rod('Iron',(x-.24,k*y,.092),(x,k*y,z),.047)
        part('Carbon',f'torus({a*.71},{a*.29},segs=20,rings=8)',(x,k*y,z),(90,0,0))
        cyl('Steel',(x,k*y,z),a*.49,.185,(90,0,0))
        cyl('Gasket',(x,k*(y+.095),z),a*.34,.022,(90,0,0))
        cyl('Alu',(x,k*(y+.115),z),a*.18,.031,(90,0,0))
    # circular insignia on cabin taper
    for r,m,o in [(.27,'Gasket',0),(.245,'Ivory',.01),(.208,'Iron',.02)]:
        cyl(m,(-2.91,k*(1.15+o),1.22),r,.03,(90,0,k*14),24)
    for w,h in [(.086,.304),(.304,.086)]: box('Ivory',(-2.91,k*1.201,1.22),(w,.024,h),0,(0,0,k*14))
fair('Ivory',[(-3.77,.28,2.08,.12),(-1.58,.694,2.438,.574),(.43,.6,2.55,.57),(1.55,.293,2.252,.104)])
for z,a,h,m in [(3,.48,.29,'Scarlet'),(3.24,.18,.472,'Steel'),(3.31,.35,.098,'Gasket'),(3.55,.298,.171,'Iron'),(3.697,.394,.114,'Alu'),(3.77,.24,.068,'Ivory')]:
    cyl(m,(0,0,z),a,h,n=20)
group='MainRotor'
for i in range(5):
    ang=12+72*i
    def pt(x,y,z):
        t=radians(ang)
        return (x*cos(t)-y*sin(t),x*sin(t)+y*cos(t),z)
    for x,l,a,m in [(.553,.673,.103,'Steel'),(.493,.11,.156,'Gasket'),(.825,.24,.132,'Iron')]:
        cyl(m,pt(x,0,3.55),a,l,(0,90,ang))
    rod('Alu',pt(.21,.14,3.28),pt(.74,.127,3.56),.031)
    for x,l,m in [(4.035,6.39,'Gasket'),(7.32,.18,'Ivory'),(7.53,.24,'Amber')]:
        box(m,pt(x,0,3.55),(l,.357,.053),.016,(5,0,ang))
group='Airframe'
cyl('Iron',(-10,0,3.22),.216,.76,(90,0,0))
group='TailRotor'
cyl('Alu',(-10,-.41,3.22),.178,.187,(90,0,0))
for i in range(4):
    a=27+90*i
    for x,l,m in [(.61,1.024,'Carbon'),(1.18,.116,'Ivory'),(1.32,.164,'Scarlet')]:
        box(m,(-10+x*cos(radians(a)),-.423,3.22+x*sin(radians(a))),(l,.049,.167),.014,(0,-a,0))
group='Hoist'
for x in [.67,1.16]:
    rod('Iron',(x,-1.04,2.11),(x,-1.66,2.19),.061)
    rod('Steel',(x,-1.08,1.91),(x,-1.61,2.19),.036)
cyl('Scarlet',(.929,-1.656,2.206),.196,.696,(0,90,0),20)
for x in [.61,.716,1.165,1.26]: cyl('Gasket',(x,-1.656,2.206),.21,.053,(0,90,0))
box('Iron',(.928,-1.67,2.023),(.253,.231,.181),.04)
group='Hook'
cyl('Carbon',(.93,-1.67,1.849),.015,.227)
cyl('Amber',(.93,-1.67,1.744),.071,.129)
part('Alu','arc_tube(center=(0,0,0),rx=0.082,rz=0.094,start=90,end=382,r=0.02)',(.93,-1.67,1.595))
group='Airframe'
cyl('Iron',(3.865,0,-.019),.214,.274)
cyl('Carbon',(3.898,0,-.183),.176,.302,(0,106,0))
cyl('Light',(4.048,0,-.229),.142,.021,(0,106,0))
for x,z in [(-4.2,1.98),(-3.46,2.155),(1.92,2.318)]:
    rod('Gasket',(x,0,z-.052),(x-.146,0,z+.423),.018)

# Cabin liner and tie-down rails
group='Interior'
box('Iron',(-.03,0,.112),(4.84,2.226,.153),.044)
box('Foam',(-.03,0,.196),(4.82,2.31,.028))
box('Liner',(-.06,0,1.979),(4.91,2.13,.172),.065)
box('Iron',(-2.254,0,1.032),(.18,2.51,1.84),.074)
for k in [-1,1]:
    box('Iron',(-1.668,k*1.074,.339),(1.54,.372,.29),.053)
    box('Liner',(-1.36,k*1.17,.575),(1.82,.093,.382),.044)
    box('Liner',(.24,k*1.062,1.844),(4.38,.21,.147),.042)
    box('Steel',(1.49,k*.944,1.034),(.14,.542,1.72),.038)
    box('Iron',(1.49,k*.681,1.043),(.154,.058,1.61),.02)
    for y in [.355,.79]:
        box('Steel',(.25,k*y,.213),(4.74,.058,.012))
        for i in range(17): box('Carbon',(-1.99+i*.28,k*y,.221),(.078,.031,.006))
    for i in range(3):
        x=-1.58+i*1.332
        box('Gasket',(x,k*.682,1.879),(.794,.196,.053),.019)
        box('Light',(x,k*.682,1.847),(.68,.105,.024),.009)
    rod('Amber',(-2.09,k*.938,1.73),(1.46,k*.938,1.73),.025)
    for x in [-2.04,-.48,1.41]: rod('Iron',(x,k*.938,1.733),(x,k*.938,1.92),.039)
for x in [-1.99,-.919,.404,1.459,2.301]:
    box('Steel',(x,0,1.878),(.065,1.94,.043),.015)
for y in [-.665,0,.665]:
    box('Foam',(-2.144,y,1.17),(.072,.629,1.32),.032)
    for z in [.814,1.152,1.49]: box('Iron',(-2.097,y,z),(.032,.571,.029))
# Crew and passenger seats with separate shoulder webbing, latches and side bolsters
def seat(x,y,a,pilot=False):
    def pad(m,i,j,z,w,d,h,r=0):
        box(m,(x+i*cos(a)-j*sin(a),y+i*sin(a)+j*cos(a),z),(w,d,h),min(.047,min(w,d,h)*.27),(r,0,degrees(a)))
    pad('Iron',0,0,.38,.413,.49,.357)
    pad('Gasket',0,0,.528,.65,.663,.089)
    pad('Foam',.041,0,.631,.62,.651,.146)
    pad('Iron',-.281,0,1.066,.114,.657,1.047)
    pad('Foam',-.189,0,1.062,.136,.592,.779)
    pad('Gasket',-.24,0,1.558,.216,.437,.244)
    pad('Orange' if not pilot else 'Steel',-.123,0,1.325,.03,.536,.133)
    for k in [-1,1]:
        pad('Gasket',-.124,k*.297,1.042,.183,.084,.712)
        pad('Carbon',-.087,k*.126,1.071,.042,.077,.674,-k*12)
        pad('Steel',-.064,k*.158,1.211,.025,.084,.062,-k*12)
        pad('Amber',-.053,k*.158,1.211,.018,.051,.023,-k*12)
        pad('Gasket',-.027,k*.177,.731,.136,.28,.046)
    pad('Alu',-.041,0,.773,.075,.156,.136)
    pad('Scarlet',.002,0,.773,.025,.083,.076)
for k in [-1,1]:
    seat(-1.653,k*.479,0)
    seat(1.992,k*.567,0,True)
for x in [-.416,.552]: seat(x,.834,-pi/2)
# Trauma bag by the entry
box('Wine',(1.333,-.955,1.043),(.245,.488,.605),.061)
box('Scarlet',(1.18,-.955,1.06),(.108,.401,.416),.038)
for w,h in [(.076,.263),(.265,.076)]:box('Ivory',(1.121,-.955,1.074),(.017,w,h))
for z in [.803,1.296]:box('Amber',(1.314,-.955,z),(.251,.493,.041),.014)
box('Orange',(-.606,-1.023,.513),(.49,.341,.559),.062)
for z in [.397,.635]:box('Gasket',(-.606,-1.023,z),(.498,.35,.069),.023)
box('Amber',(-.606,-1.023,.802),(.228,.082,.064),.021)
for x in [-.9,1.147]:
    cyl('Ivory',(x,.996,.989),.106,1.07)
    for z in [.565,1.296]: cyl('Gasket',(x,.996,z),.12,.055)
    for z in [.565,1.296]: box('Iron',(x,1.186,z),(.131,.39,.051),.012)
    cyl('Green',(x,.996,1.491),.108,.078)
    cyl('Steel',(x,.996,1.573),.056,.108)
box('Iron',(2.79,0,.132),(.872,1.68,.155),.043)
# Instrument binnacle
group='Cockpit'
box('Gasket',(2.99,0,.716),(.549,1.787,.869),.09)
box('Carbon',(2.939,0,1.158),(.631,1.977,.091),.035)
box('Iron',(2.68,0,.932),(.085,1.87,.402),.034)
box('Iron',(2.295,0,.486),(1.46,.347,.584),.046)
for i,y in enumerate([-.688,-.27,.27,.688]):
    box('Carbon',(2.621,y,.948),(.062,.395,.336),.023)
    box('Foam',(2.584,y,.953),(.017,.324,.254))
    for j in range(5):
        box('Green' if i%2 else 'Blue',(2.571,y-.136,.867+.04*j),(.01,.018,.023))
        box('Amber',(2.571,y+.137,.884+.036*j),(.01,.021,.008))
    if i%2:
        for r,m in [(.103,'Green'),(.094,'Gasket'),(.064,'Iron'),(.058,'Gasket')]: cyl(m,(2.561+r*.14,y,.953),r,.01,(0,90,0),24)
        rod('Green',(2.554,y,.953),(2.554,y+.058,1.029),.006)
    else:
        box('Blue',(2.571,y,1.004),(.009,.217,.113))
        box('Orange',(2.571,y,.906),(.009,.217,.077))
        box('Ivory',(2.562,y,.949),(.009,.218,.01),0,(12,0,0))
    for j in range(5):box('Steel',(2.579,y-.113+j*.054,.809),(.025,.033,.018))
for k in [-1,1]:
    rod('Iron',(2.389,k*.556,.207),(2.389,k*.556,.726),.032)
    rod('Gasket',(2.389,k*.556,.725),(2.27,k*.556,.892),.042)
    cyl('Red',(2.274,k*.556,.897),.024,.039)
    for i in range(6):
        box('Gasket',(1.865+i*.097,k*.076,.785),(.072,.119,.025))
        for j in range(3):box(['Blue','Iron','Amber'][j],(1.865+i*.097,k*(.039+j*.036),.804),(.04,.022,.015))
    rod('Alu',(2.537,k*.074,.758),(2.464,k*.074,.926),.015)
    cyl('Carbon',(2.46,k*.074,.922),.038,.113,(90,0,0))
box('Gasket',(2.12,0,1.824),(1.16,.51,.145),.041)
for i in range(8):
    for j in range(4):box(['Steel','Carbon','Red','Steel'][j],(1.711+i*.116,-.15+.099*j,1.739),(.061,.052,.034))
P('Rescue.sculta').write_text('\n'.join(lines), encoding='ascii')
subprocess.run([P.home()/'.codex/skills/sculta/sculta.exe','eval','--strict','--scene','--out','raw.glb','Rescue.sculta'],check=True)
