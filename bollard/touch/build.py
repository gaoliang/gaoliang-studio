"""HEAVY DUTY. Procedural Blender short. Dimensions in scene units of 20 cm."""
import bpy, math, random, json
from math import sin,cos,pi,exp,sqrt,atan2
from mathutils import Vector as V
from pathlib import Path
import numpy as np
ROOT=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene;s.name='Heavy duty   /   multi-touch'
rng=np.random.default_rng(1698);random.seed(3682);U=random.uniform
TAU=2*pi;R=1.19;X=1.735;Z=.414;W=8.15;N=360;CAMZ=1.22
alpha=math.radians(26);a=sin(alpha);b=cos(alpha)
E=V((0,-b,a));UP=V((0,a,b));RIGHT=V((1,0,0));C=V((0,0,CAMZ))
def sat(t):return max(0,min(1,t))
def smooth(t):
    t=sat(t);return t*t*(3-2*t)
def step(t,l,r):return smooth((t-l)/(r-l))
def g(t,c,w):return exp(-((t-c)/w)**2)
def key(o,k,v,f):
    setattr(o,k,v);o.keyframe_insert(data_path=k,frame=f)
def col(n):
    c=bpy.data.collections.new(n);s.collection.children.link(c);return c
stage=col('01    /    Porcelain studio')
base=col('02    /    Detent and casing')
stone=col('03    /    Granite bollard')
debris=col('05    /    Grit')
def obj(n,d,c):
    o=bpy.data.objects.new(n,d);c.objects.link(o);return o
def mesh(n,v,fs,m,c,sm=True):
    d=bpy.data.meshes.new(n);d.from_pydata(v,[],fs);d.update()
    for p in (m if isinstance(m,list) else [m]):d.materials.append(p)
    if sm:d.polygons.foreach_set('use_smooth',np.ones(len(fs),dtype=bool))
    return obj(n,d,c)
def material(n,rgb,rough=.55,metal=0):
    m=bpy.data.materials.new(n);m.use_nodes=True;m.diffuse_color=(*rgb,1)
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=m.diffuse_color;p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
    return m,p
def node(m,k,x,y):
    t=m.node_tree.nodes.new('ShaderNode'+k);t.location=(x,y);return t
def link(m,x,y):m.node_tree.links.new(x,y)
# Seamless synthetic aggregate. The mineral grains and pores are finite in world space.
def noise(n,k):
    z=rng.random((k,k),dtype='f');u=np.arange(n,dtype='f')*(k/n);i=u.astype('i');j=(i+1)%k
    u-=i;u=u*u*(3-2*u)
    row=z[:,i]*(1-u)+z[:,j]*u
    return row[i]*(1-u[:,None])+row[j]*u[:,None]
def stepmap(a,lo,hi):return np.clip((a-lo)/(hi-lo),0,1)
def tint(w,rgb):return w[:,:,None]*np.asarray(rgb,dtype='f')
def granite(n):
    # Several sizes of quartz, biotite and weathered feldspar with broken edges.
    coarse=noise(n,32)
    mid=noise(n,156);fine=noise(n,382);spark=noise(n,860)
    field=.34*noise(n,93)+.35*mid+.19*fine+.12*spark+.087*(coarse-.5)
    mica=stepmap(field,.586,.616)
    quartz=stepmap(.72*noise(n,118)+.28*fine,.39,.432)
    snow=stepmap(.42*mid+.42*fine+.16*spark,.623,.68)
    black=stepmap(.52*fine+.48*noise(n,306),.712,.76)
    value=(.29+.164*quartz+.18*snow+.21*(spark-.5)+.12*(fine-.5)+.102*(coarse-.5))
    value*=1-.891*mica
    value*=1-.88*black
    oxide=stepmap(.56*noise(n,56)+.44*noise(n,237),.675,.825)
    return tint(value,(.935,.977,1.0))+tint(oxide*(1-mica),(.104,.044,.008))

def concrete(n):
    field=.51+.065*(noise(n,7)-.5)+.084*(noise(n,43)-.5)+.1*(noise(n,252)-.5)+.13*(noise(n,625)-.5)
    field*=1-.33*stepmap(noise(n,381),.758,.925)
    for j in range(1330):
        x,y=rng.integers(0,n,2);r=U(.43,1.4)+3.7*random.random()**9
        x0=max(0,int(x-r-2));x1=min(n,int(x+r+3));y0=max(0,int(y-r-2));y1=min(n,int(y+r+3))
        Y,X1=np.ogrid[y0:y1,x0:x1];d=np.hypot((X1-x)/U(.76,1.13),Y-y)/r
        field[y0:y1,x0:x1]*=1.-U(.28,.756)*stepmap(d,1.12,.61)
    return tint(field,(1,.954,.883))
def tile(n,arr):
    h,w=arr.shape[:2]
    im=bpy.data.images.new(n,w,h,alpha=False,float_buffer=True);im.colorspace_settings.name='Non-Color'
    data=np.ones((h,w,4),dtype='f');data[:,:,:3]=np.maximum(arr,0)
    im.pixels.foreach_set(data.ravel());im.update();im.pack();return im
def aggregate(m,p,im,scale,depth,factor=1):
    tc=node(m,'TexCoord',-1250,140);vec=node(m,'VectorMath',-1020,140)
    vec.operation='SCALE';vec.inputs['Scale'].default_value=scale
    link(m,tc.outputs['Object'],vec.inputs[0])
    t=node(m,'TexImage',-790,155);t.image=im;t.projection='BOX';t.projection_blend=.22
    link(m,vec.outputs[0],t.inputs[0])
    mix=node(m,'MixRGB',-450,175);mix.blend_type='MULTIPLY';mix.inputs[0].default_value=1
    if isinstance(factor,float) or isinstance(factor,int):factor=(factor,)*3
    mix.inputs[2].default_value=(*factor,1)
    link(m,t.outputs[0],mix.inputs[1]);link(m,mix.outputs[0],p.inputs['Base Color'])
    bump=node(m,'Bump',-410,-156);bump.inputs['Strength'].default_value=.46;bump.inputs['Distance'].default_value=depth
    link(m,t.outputs[0],bump.inputs['Height']);link(m,bump.outputs[0],p.inputs['Normal'])
    return mix
def mattegrain(m,p,freq=142,depth=.009,strength=.34):
    tc=node(m,'TexCoord',-945,-135);n=node(m,'TexNoise',-696,-135)
    n.inputs['Scale'].default_value=freq;n.inputs['Detail'].default_value=2
    link(m,tc.outputs['Object'],n.inputs[0])
    t=node(m,'Bump',-400,-115);t.inputs['Distance'].default_value=depth;t.inputs['Strength'].default_value=strength
    link(m,n.outputs[0],t.inputs['Height']);link(m,t.outputs[0],p.inputs['Normal'])
    return n
gneiss,p=material('芝麻灰 / sawn and honed granite',(.30,.31,.32),.33)
mix=aggregate(gneiss,p,tile('Biotite, quartz and feldspar',granite(1280)),.412,.0067,.794)
def remap(m,x,lo,hi,u,v,px,py):
    q=node(m,'MapRange',px,py)
    for i,a0 in enumerate([lo,hi,u,v]):q.inputs[i+1].default_value=a0
    link(m,x,q.inputs[0]);return q.outputs[0]
def op2(m,typ,x,y,px,py):
    q=node(m,'Math',px,py);q.operation=typ
    for i,v0 in enumerate([x,y]):
        if isinstance(v0,(int,float)):q.inputs[i].default_value=v0
        else:link(m,v0,q.inputs[i])
    return q.outputs[0]
def mult(m,src,fac,x,y):
    n=node(m,'MixRGB',x,y);n.blend_type='MULTIPLY';n.inputs[0].default_value=1
    link(m,src,n.inputs[1]);link(m,fac,n.inputs[2]);return n.outputs[0]
def split(m,pin,x,y):
    sep=node(m,'SeparateXYZ',x,y);link(m,pin,sep.inputs[0]);return sep.outputs
tc=node(gneiss,'TexCoord',-1530,810)
z=split(gneiss,tc.outputs['Object'],-1230,784)[2]
n=node(gneiss,'TexNoise',-1210,554);n.inputs['Scale'].default_value=5.4;n.inputs['Detail'].default_value=5
link(gneiss,tc.outputs['Object'],n.inputs[0])
level=op2(gneiss,'ADD',z,op2(gneiss,'MULTIPLY',n.outputs[0],.239,-880,651),-674,771)
dirt=remap(gneiss,level,-1.292,-.845,.405,.94,-433,712)
rough=remap(gneiss,level,-.99,-.58,.62,.206,-429,1041)
link(gneiss,mult(gneiss,mix.outputs[0],dirt,-144,418),p.inputs[0])
link(gneiss,op2(gneiss,'ADD',rough,op2(gneiss,'MULTIPLY',n.outputs[0],.146,-199,982),-15,953),p.inputs['Roughness'])

cast=tile('Cast mineral / entrained air',concrete(848))
cement,p=material('Shell / honed limestone',(.60,.55,.49),.69)
aggregate(cement,p,cast,.245,.041,(.88,.902,.934))
liner,p=material('Hardened cast bed',(.182,.17,.158),.61)
linerTint=aggregate(liner,p,cast,.252,.018,.29)
rubber,p=material('Dark seam',(.035,.035,.029),.577)
mattegrain(rubber,p)
rim,p=material('Brushed steel',(.51,.49,.46),.28,.84)
lamp,bulb=material('Signal / green',(.45,.46,.42),.35,.235)
safety,p=material('Red acrylic microprismatic sheeting',(.71,.007,.002),.31)
p.inputs['Coat Weight'].default_value=.27;p.inputs['Coat Roughness'].default_value=.196
tc=node(safety,'TexCoord',-1480,129)
noise1=node(safety,'TexNoise',-1230,-420);noise1.inputs['Scale'].default_value=46.;noise1.inputs['Detail'].default_value=4
link(safety,tc.outputs['Object'],noise1.inputs[0])
h,w,_=split(safety,tc.outputs['UV'],-1190,511)
edges=[]
for y,kind in [(490,'ADD'),(745,'SUBTRACT')]:
    v=op2(safety,kind,h,w,-997,y)
    frac=op2(safety,'FRACT',op2(safety,'MULTIPLY',v,4,-826,y),0,-645,y)
    edges.append(remap(safety,frac,.03,.224,.72,1,-478,y))
cell=op2(safety,'MULTIPLY',*edges,-263,627)
grit=remap(safety,noise1.outputs[0],.22,.78,.68,1.45,-661,-199)
filmcol=node(safety,'MixRGB',-310,194)
filmcol.inputs[1].default_value=(.483,.006,.004,1)
filmcol.inputs[2].default_value=(.95,.012,.006,1)
link(safety,noise1.outputs[0],filmcol.inputs[0])
link(safety,mult(safety,filmcol.outputs[0],op2(safety,'MULTIPLY',cell,grit,-141,500),24,380),p.inputs[0])
t=node(safety,'Bump',-350,-306);t.inputs['Distance'].default_value=.0027;t.inputs['Strength'].default_value=.33
link(safety,noise1.outputs[0],t.inputs['Height']);link(safety,t.outputs[0],p.inputs['Normal'])

sunken,p=material('Inset / seal',(.042,.046,.042),.41,.13)
white,p=material('O / off white',(.71,.683,.64),.4,.1)
green,light=material('I / active',(.38,.405,.385),.29,.1)
def capsule(n,L,profile,mats,c=base):
    # Every pair defines a radius, elevation and material for the following span.
    v=[];fs=[];ix=[];steps=96
    for r,z,m in profile:
        if z>.17:z+=.16
        for side in [1,-1]:
            for k in range(steps+1):
                u=k*pi/steps-pi/2+(pi if side<0 else 0)
                v.append((side*L+r*cos(u),r*sin(u),z))
    q=2*(steps+1)
    for k in range(len(profile)-1):
        for j in range(q):
            u=k*q+j;w=k*q+(j+1)%q
            fs.append((u,w,w+q,u+q));ix.append(profile[k][2])
    fs+=[tuple(range(len(v)-q,len(v))),tuple(reversed(range(q)))];ix+=[profile[-1][2],profile[0][2]]
    o=mesh(n,v,fs,mats,c)
    o.data.polygons.foreach_set('material_index',np.array(ix,dtype='i'));return o
case=capsule('Toggle  /  cast trough',X,[
(1.377,.014,2),(1.46,.019,2),(1.49,.037,2),(1.49,.068,2),
(1.528,.071,0),(1.575,.104,0),(1.598,.142,0),(1.6,.175,0),(1.6,.411,0),(1.597,.451,0),
(1.581,.492,0),(1.555,.514,0),(1.529,.526,0),(1.498,.53,0),(1.463,.53,0),
(1.422,.53,0),(1.401,.528,0),(1.375,.516,0),(1.353,.486,0),(1.341,.439,2),
(1.339,.424,3),(1.333,.402,3),(1.332,.357,2),(1.328,.337,1),(1.324,.304,1),
(1.308,.28,1),(1.274,.26,1),(1.242,.254,1),(1.165,.254,1)], [cement,liner,rubber,lamp])
def rounded(n,loc,size,m,c,bev=.014):
    x,y,z=[h*.5 for h in size]
    v=[(a*x,b*y,d*z) for d in [-1,1] for b in [-1,1] for a in [-1,1]]
    o=mesh(n,v,[(0,2,3,1),(4,5,7,6),(0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6)],m,c,False)
    o.location=loc
    if bev:
        t=o.modifiers.new('Round over','BEVEL');t.width=bev;t.segments=5
        t.harden_normals=True
    return o
def torus(n,x,y,z,r,w,m):
    v=[];f=[]
    for i in range(120):
        for j in range(14):
            theta=i*TAU/120;phi=j*TAU/14
            v.append((x+(r+w*cos(phi))*cos(theta),y+(r+w*cos(phi))*sin(theta),z+w*sin(phi)))
            f.append((i*14+j,((i+1)%120)*14+j,((i+1)%120)*14+(j+1)%14,i*14+(j+1)%14))
    return mesh(n,v,f,m,base)
# Road marking enamel, set into the concrete under the two end stops.
o=torus('OFF ring',X,0,0,.445,.075,white)
o.scale.z=.042;o.location.z=Z+.0008
o=rounded('ON line',(-X,0,Z+.001),(.161,1.044,.004),green,base,.001)
# A turned one-piece street bollard. All dimensions are in the same local
# reference frame so feldspar and mica continue across the foot and the neck.
hub=obj('Granite slider',None,stone)
def turn(name,spans,mats,jitter=0):
    q=400;v=[];f=[];ix=[]
    for j,(rad,z,mat) in enumerate(spans):
        for i in range(q):
            u=TAU*i/q
            # Tiny broken arrises and pitting on the edges of the stone lathe cut.
            defect=.0011*(sin(39*u+2*z)+sin(51*u+3*z))+.0006*sin(99*u-z)
            edgewear=0
            if z<-.92:
                for x,c,w,d in chips:
                    edgewear+=g((u-x+pi)%TAU-pi,0,w)*g(z,c,.038)*d
            r=max(.00004,rad+jitter*(defect-edgewear*(1+.2*sin(130*u))))
            v.append((r*cos(u),r*sin(u),z))
            if j:
                a1=j*q+i;a2=j*q+(i+1)%q
                f.append((a1-q,a2-q,a2,a1));ix.append(spans[j-1][2])
    f += [tuple(reversed(range(q))),tuple(range(len(v)-q,len(v)))]
    ix += [0,0]
    o=mesh(name,v,f,mats,stone)
    o.data.polygons.foreach_set('material_index',np.asarray(ix,dtype='i'))
    o.parent=hub
    return o
chips=[(U(0,TAU),random.choice([-1.379,-1.35,-1.075,-1.03]),U(.013,.066),U(.004,.033)) for _ in range(69)]
# Plinth, chamfer and a shallow undercut at the throat.
profile=[(.57,-1.400,0),(.908,-1.400,0),(.941,-1.386,0),(.962,-1.361,0),
         (.963,-1.342,0),(.963,-1.093,0),(.961,-1.073,0),(.955,-1.064,0),
         (.906,-1.017,0),(.895,-1.012,0),(.875,-1.010,0),(.721,-1.010,0),
         (.687,-1.005,0),(.660,-.985,0),(.656,-.965,0),(.675,-.944,0)]
for j in range(88):
    lat=-.906+(.906-.119)*j/87
    profile.append((R*cos(lat),R*sin(lat),0))
# Cut a narrow, flat-bottomed channel. The tape sits inside the stone, between
# small exposed lips, with a 5 mm gap instead of the old polished chrome trim.
profile.extend([(1.181,-.134,0),(1.177,-.128,0),(1.164,-.123,1),(1.16,-.121,1),
                (1.16,.122,1),(1.164,.124,0),(1.177,.128,0),(1.181,.134,0)])
for j in range(130):
    lat=.119+(pi/2-.119-.0003)*j/129
    profile.append((R*cos(lat),R*sin(lat),0))
ball=turn('Turned sesame granite / full plinth',profile,[gneiss,sunken],1)
# Flexible reflector film with a narrow lap joint, imperfect hand alignment
# and a few exposed patches of the milled recess.
q=960;v=[];f=[];uv=[]
for i in range(q+1):
    u=-.969+(TAU+.032)*i/q
    edge=.0025*sin(7*u)+.002*sin(3*u)+.0018*sin(13*u)
    for j in range(9):
        t=j/8;z=.214*(t-.5)+edge+.004*(i/q-.5)
        z+=.013*g(u,4.348,.038)*(1-t)**7-.013*g(u,5.206,.035)*t**5
        r=1.166+.0005*sin(51*u+4*t)+.001*sin(17*u+t)+.005*step(i,q-9,q-4)
        if j in (0,8):r-=.0014
        v.append((r*cos(u),r*sin(u),z))
        uv.append((i/q*27,t*.798))
        if j and i:
            k=i*9+j
            f.append((k-10,k-1,k,k-9))
film=mesh('Reflective film / lapped end',v,f,safety,stone)
film.parent=hub
uvs=film.data.uv_layers.new(name='Hex cells')
verts=np.asarray(uv,dtype='f')
uvs.data.foreach_set('uv',verts[np.asarray([loop.vertex_index for loop in film.data.loops])].ravel())

scuff,p=material('Abraded track',(.153,.145,.129),.69)
scrape=aggregate(scuff,p,cast,.35,.01,.238)
# Timing uses 0-based video samples, with a separate closure pose at 360.
def progress(t):
    nudge=.043*step(t,31,52)*(1-step(t,53,67))+.0026*g(t,47,9)*sin(t*1.8)*step(t,31,36)*(1-step(t,59,67))
    start=.028*step(t,121,153)+.0026*g(t,143,13)*sin(t*1.36)*step(t,121,129)
    r=sat((t-147)/80)
    carry=.972*(.58*r**2+.42*smooth(r))
    retract=sat((t-279)/57)
    w=(start+carry)*(1-retract**2.09)
    if t>=227:w-=.013*g(t,231,5.4)*sin((t-227)*.353)*exp(-.10*(t-227))
    if 336<t<=357:w+=.012*abs(sin(.35*(t-336)))*exp(-.161*(t-336))*(1-step(t,348,357))
    return max(0,min(1,nudge+w))
def state(t):return step(t,226,232)*(1-step(t,293,301))
def slide(t):
    t0=step(t,148,167)*(1-step(t,198,224))
    # A short release after each stick, below a pixel. No motion at rest.
    stick=.0056*t0*sin(.716*t+.30*sin(t*.33))
    return -X+2*X*progress(t)+stick
def blend(col1,col2,t):return tuple(x*(1-t)+y*t for x,y in zip(col1,col2))
for t in range(N+1):
    x=slide(t);z=Z+1.4
    key(hub,'location',(x,0,z),t+1)
    l=state(t)
    key(scrape.inputs[2],'default_value',blend((.208,.217,.21,1),(.036,.401,.114,1),l),t+1)
    key(linerTint.inputs[2],'default_value',blend((.184,.192,.198,1),(.018,.39,.094,1),l),t+1)
    for p in [bulb,light]:
        p.inputs['Emission Color'].default_value=(.09,1,.30,1) if p==bulb else (.73,1,.73,1)
        key(p.inputs['Emission Strength'],'default_value',l*(2.01 if p==bulb else 1.85),t+1)
        key(p.inputs['Base Color'],'default_value',blend((.415,.408,.384,1),(.032,.714,.155,1),l),t+1)
# Two impacts. Pebbles ejected from beneath the pressure plate. 20 cm per scene unit.
sand,p=material('Dry stone',(.588,.498,.41),.793)
smoke,p=material('Limestone dust',(.65,.575,.454),.93)
tc=node(smoke,'TexCoord',-1240,270)
def op(kind,start,x,y):
    m=node(smoke,'Math',x,y);m.operation=kind
    for i,k in enumerate(start):
        if isinstance(k,(float,int)):m.inputs[i].default_value=k
        else:link(smoke,k,m.inputs[i])
    return m.outputs[0]
v=node(smoke,'VectorMath',-1000,370);v.operation='DISTANCE';v.inputs[1].default_value=(.5,.5,.5)
link(smoke,tc.outputs['Generated'],v.inputs[0])
n=node(smoke,'TexNoise',-1003,80);n.inputs['Scale'].default_value=6.;n.inputs['Detail'].default_value=3.
link(smoke,tc.outputs['Generated'],n.inputs[0])
d=op('SUBTRACT',[1,op('MULTIPLY',[v.outputs['Value'],2.08],-805,401)],-630,397)
clamped=op('MAXIMUM',[0,d],-483,454)
den=op('MULTIPLY',[clamped,n.outputs[0]],-264,480)
color=node(smoke,'ObjectInfo',-397,735)
fade=op('MULTIPLY',[den,color.outputs['Alpha']],-67,542)
mix=node(smoke,'MixShader',391,425);trans=node(smoke,'BsdfTransparent',10,524)
link(smoke,fade,mix.inputs[0]);link(smoke,trans.outputs[0],mix.inputs[1]);link(smoke,p.outputs[0],mix.inputs[2])
link(smoke,mix.outputs[0],smoke.node_tree.nodes.get('Material Output').inputs[0])
def show(o,begin,last):
    for k in ['hide_render','hide_viewport']:
        for t,w in [(begin-1,True),(begin,False),(last,False),(last+1,True)]:key(o,k,w,1+t)
for side,hit in [(1,227),(-1,336)]:
    for i in range(66):
        angle=U(-1.57,1.57) if i<48 else U(0,TAU)
        direction=V((side*cos(angle),sin(angle),0))
        n=hit+random.randint(0,3)
        life=random.randint(13,27) if side==1 else random.randint(11,20)
        speed=U(1.38,4.34);height=U(.138,.64)
        size=.008+.020*random.random()**2
        v=[(-.93,-.2,-.44),(.41,-.72,-.61),(.94,.29,-.35),(-.33,.73,-.29),(-.28,.03,.87),(.06,.02,-.88)]
        v=[(x*U(.85,1.23),y*U(.74,1.44),z*U(.5,1.1)) for x,y,z in v]
        fs=[(j,(j+1)%4,4) for j in range(4)]+[((j+1)%4,j,5) for j in range(4)]
        o=mesh('Spall',v,fs,random.choice([cement,rubber,sand,sand]),debris,False)
        show(o,n,n+life)
        phase=U(0,3)
        for j in range(life+1):
            u=j/life
            h=Z+height*4*u*(1-u)
            d=.968+speed*j/60
            h=max(h,.71 if d>1.30 and d<1.618 else Z)
            sz=size*(1-step(u,.635,1))*step(j,-.4,1.65)
            key(o,'location',V((X*side,0,h))+direction*d,n+j+1)
            key(o,'scale',(sz,sz,sz),n+j+1)
            key(o,'rotation_euler',(phase+u*3.4,u*6.6,phase+u*4),n+j+1)
    for i in range(11):
        t=hit+random.randint(0,3)
        angle=U(-1.9,1.93)
        D=V((side*cos(angle),sin(angle),0))
        life=random.randint(18,33) if side>0 else random.randint(14,19)
        q=[(-1,-1,0),(1,-1,0),(1,1,0),(-1,1,0)]
        o=mesh('Displaced dust',q,[(0,1,2,3)],smoke,debris)
        show(o,t,t+life);o.rotation_euler=(pi/2-alpha,0,0)
        o.visible_shadow=False;o.visible_glossy=False;o.visible_diffuse=False
        width=U(.31,.63);speed=U(.48,.91)
        for j in range(life+1):
            u=j/life
            r=.792+speed*(1-(1-u)**3)
            size=(.22+u**.72)*width
            key(o,'location',V((side*X,0,Z+.135+.52*u))+D*r,t+j+1)
            key(o,'scale',(size*1.3,size,.1),t+j+1)
            key(o,'color',(1,1,1,.83*step(u,0,.16)*(1-step(u,.231,1))),t+j+1)

# Infinite warm-white sweep. The sun and sky give uniform incident light.
def look(o,to):o.rotation_euler=(V(to)-o.location).to_track_quat('-Z','Y').to_euler()
floor,p=material('Seamless backdrop',(.722,.692,.648),.91)
p.inputs['Specular IOR Level'].default_value=.14
mesh('Ivory', [(-80,-80,.127),(80,-80,.127),(80,80,.127),(-80,80,.127)],[(0,1,2,3)],floor,stage,False)
d=bpy.data.lights.new('Large diffused key','SUN');d.angle=.335;d.energy=5.63;d.color=(1,.932,.84)
o=obj('Softbox',d,stage);o.location=(-4.32,2.54,7.11);look(o,(0,0,0))
s.world=bpy.data.worlds.new('Studio skylight');s.world.use_nodes=True
bg=s.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.844,.912,1,1);bg.inputs[1].default_value=.70

# Two shallow arcs cut by grit into the track as the base slides along it.
dustmat,p=material('Residue on track',(.228,.196,.152),.89)
for side in (-1,1):
    for j in range(48):
        y=side*U(.58,.91)
        x=U(-2.01,1.57);length=U(.056,.93)
        w=U(.0012,.006)
        fx=mesh('Scrape',[(x,y,Z+.00052),(x+length*.26,y-w,Z+.0006),
             (x+length,y+.001,Z+.00053),(x+.24*length,y+w,Z+.00057)],[(0,1,2,3)],scuff,base,False)
    for j in range(75):
        y=side*U(.865,1.264);x=U(-X,X)
        h=U(.001,.014)
        o=mesh('Trapped grit',[(0,0,0),(h*2,.002,0),(.002,h*1.13,0),(h,.3*h,h*.94)],
               [(0,2,1),(0,1,3),(1,2,3),(2,0,3)],random.choice([rubber,cement,dustmat]),base,False)
        o.location=(x,y,Z);o.rotation_euler.z=U(-3.14,3.14)
cam=obj('Camera  /  macro',bpy.data.cameras.new('Product'),stage);s.camera=cam;cam.data.type='ORTHO';cam.data.ortho_scale=W
cam.location=C+E*14;look(cam,C)
for t in range(N+1):
    q1=max(0,t-227);q2=max(0,t-336)
    kick=(exp(-q1*.204)*sin(q1*1.336) if t>=227 else 0)+(exp(-q2*.239)*sin(q2*1.148) if t>=336 else 0)
    kick*=1-step(t,351,359)
    key(cam,'location',C+E*14+UP*(.044*kick)+RIGHT*(.029*kick),t+1)
s.render.engine='CYCLES';s.render.resolution_x=s.render.resolution_y=1080;s.render.resolution_percentage=100
s.render.fps=60;s.render.fps_base=1;s.frame_start=1;s.frame_end=N
s.render.image_settings.file_format='PNG';s.render.image_settings.compression=10;s.render.filepath='//frames/'
s.cycles.samples=16;s.cycles.use_denoising=True;s.cycles.use_adaptive_sampling=False
s.cycles.max_bounces=3;s.cycles.diffuse_bounces=1;s.cycles.glossy_bounces=2;s.cycles.sample_clamp_indirect=3
s.cycles.seed=47;s.cycles.use_animated_seed=False
s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.035
s.unit_settings.system='METRIC';s.unit_settings.scale_length=.20
for f,n in [(1,'Off'),(14,'One finger'),(54,'Slip'),(90,'Three fingers'),(154,'Breakaway'),(228,'Land'),(233,'On'),(280,'Release'),(337,'Off again'),(361,'Loop')]:
    s.timeline_markers.new(n,frame=f)
# Screen space for the post-render touch layer. Locations are in 1080px units.
track=[(round(1080*(.5+slide(t)/W),4),round(1080*(.5-(Z+1.4-CAMZ)*b/W),4)) for t in range(N)]
(ROOT/'track.json').write_text(json.dumps(track))
s.frame_set(150)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA';area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='MATERIAL'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Touch.blend'),compress=True)
