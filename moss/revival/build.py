"""Dew / 02. Generate the complete editable rig from an empty Blender scene."""
import bpy, math, random, os, sys
from pathlib import Path
from math import sin,cos,pi,exp,sqrt,atan2
from mathutils import Vector as V, Quaternion
from random import random as rand,uniform as U, choice
import numpy as np
random.seed(5231)
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from water import solve,motion,noise,cracks,mask,ramp
mode=sys.argv[sys.argv.index('--')+1]
assert mode in ('01','02')
CLAY=mode=='02'
ROOT=HERE/mode
(ROOT/'qa').mkdir(exist_ok=True,parents=True)
s=bpy.context.scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
s.render.engine='CYCLES'
s.cycles.samples=12
s.cycles.use_denoising=True
s.cycles.max_bounces=8
s.cycles.diffuse_bounces=1
s.cycles.glossy_bounces=3
s.cycles.transmission_bounces=6
s.cycles.transparent_max_bounces=6
s.cycles.caustics_refractive=False
s.cycles.caustics_reflective=False
s.cycles.sample_clamp_indirect=4
s.cycles.use_animated_seed=False
s.cycles.seed=733
s.cycles.use_adaptive_sampling=False
s.render.image_settings.compression=15
s.render.resolution_x=s.render.resolution_y=1080
s.render.resolution_percentage=100
s.render.image_settings.file_format='PNG'
s.render.fps=60;s.render.fps_base=1
s.view_settings.view_transform='AgX'
s.view_settings.look='AgX - Medium High Contrast'
s.view_settings.exposure=.15
N=300
s.frame_start=1;s.frame_end=N
s.render.filepath='//frames/dew-'
s.unit_settings.system='METRIC'
s.unit_settings.scale_length=.002
def collection(n):
    c=bpy.data.collections.new(n);s.collection.children.link(c);return c
bed=collection('01   /   Living moss')
garden=collection('02   /   Oxeye daisies and ferns')
dew=collection('03   /   Water lens and spray')
studio=collection('04   /   Sunlight and porcelain')
def put(o,c):
    c.objects.link(o);return o
def move(o,c):
    for k in list(o.users_collection):k.objects.unlink(o)
    return put(o,c)
def sat(a):return max(0,min(1,a))
def soft(t):
    t=sat(t);return t*t*(3-2*t)
def span(t,a,b):return soft((t-a)/(b-a))
def pulse(t,c,w):return exp(-((t-c)/w)**2)
def key(o,k,f,value):
    setattr(o,k,value);o.keyframe_insert(data_path=k,frame=f)
def on(t):return span(t,.6,3.65)
def newmat(name,col,rough=.4,coat=0):
    m=bpy.data.materials.new(name);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF')
    p.inputs['Base Color'].default_value=(*col,1)
    p.inputs['Roughness'].default_value=rough
    p.inputs['Coat Weight'].default_value=coat
    p.inputs['Coat Roughness'].default_value=.19
    return m,p
def link(m,a,b):m.node_tree.links.new(a,b)
leaf,lp=newmat('Chlorophyll   /   wet cuticles',(.085,.28,.015),.415,.09)
vc=leaf.node_tree.nodes.new('ShaderNodeVertexColor');vc.layer_name='Sap';vc.location=(-320,300)
link(leaf,vc.outputs[0],lp.inputs['Base Color'])
lp.inputs['Specular IOR Level'].default_value=.25
felt,fp=newmat('Understory   /   velvet',(.024,.090,.004),.85)
white,wp=newmat('Petal   /   ivory',(.99,.94,.79),.43)
gold,gp=newmat('Pollen   /   marigold',(.91,.29,.002),.55)
stem,sp=newmat('Soft shoots',(.125,.275,.012),.5)
water=bpy.data.materials.new('Morning dew   /   IOR 1.333');water.use_nodes=True
nt=water.node_tree;nt.nodes.clear()
def node(typ,x,y):
    n=nt.nodes.new(typ);n.location=(x,y);return n
out=node('ShaderNodeOutputMaterial',420,120)
glass=node('ShaderNodeBsdfGlass',-240,180)
glass.inputs['Color'].default_value=(.995,.999,1,1)
glass.inputs['Roughness'].default_value=.012;glass.inputs['IOR'].default_value=1.333
trans=node('ShaderNodeBsdfTransparent',-230,-30)
trans.inputs[0].default_value=(.63,.682,.628,1)
path=node('ShaderNodeLightPath',-490,430)
mix=node('ShaderNodeMixShader',130,150)
for a,b in [(path.outputs['Is Shadow Ray'],mix.inputs[0]),(glass.outputs[0],mix.inputs[1]),(trans.outputs[0],mix.inputs[2]),(mix.outputs[0],out.inputs[0])]:link(water,a,b)
def mesh(n,vs,fs,m,c,cols=None,smooth=True):
    data=bpy.data.meshes.new(n);data.from_pydata(vs,[],fs);data.update()
    ob=put(bpy.data.objects.new(n,data),c);data.materials.append(m)
    if smooth:data.polygons.foreach_set('use_smooth',np.ones(len(data.polygons),dtype=np.bool_))
    if cols:
        attr=data.color_attributes.new(name='Sap',domain='POINT',type='FLOAT_COLOR')
        arr=np.ones((len(cols),4),np.float32);arr[:,:3]=np.asarray(cols,dtype=np.float32)
        attr.data.foreach_set('color',arr.ravel())
    return ob
class Batch:
    def __init__(self):
        self.v=[];self.f=[];self.c=[];self.bent=[]
    def add(self,v,f,c=None):
        i=len(self.v);self.v.extend(v)
        self.f.extend([tuple(i+j for j in face) for face in f])
        if c:self.c.extend(c)
    def make(self,n,m,c):return mesh(n,self.v,self.f,m,c,self.c)
def tint(c,t):return tuple(v*t for v in c)
# Local response to the transport grid. Red and green are arrival times in
# units of six seconds, blue is saturation. The same field drives the rigs.
field,uptake,free=solve(CLAY,ROOT)
def packed(name,data):
    im=bpy.data.images.new(name,data.shape[1],data.shape[0],float_buffer=True,alpha=False)
    im.colorspace_settings.name='Non-Color'
    q=np.ones((*data.shape[:2],4),dtype=np.float32);q[:,:,:3]=data
    im.pixels.foreach_set(q.ravel());im.update();im.pack()
    return im
fieldTex=packed('Hydration | entry, rise, extent',field)
def shader(m,typ,x,y):
    n=m.node_tree.nodes.new('ShaderNode'+typ);n.location=(x,y);return n
def setin(m,s,x):
    if isinstance(x,(float,int,tuple)):s.default_value=x
    else:link(m,x,s)
def mathnode(m,kind,x,y,px,py):
    a=shader(m,'Math',px,py);a.operation=kind
    setin(m,a.inputs[0],x);setin(m,a.inputs[1],y);return a.outputs[0]
def blend(m,w,x,y,px,py,kind='MIX'):
    a=shader(m,'MixRGB',px,py);a.blend_type=kind
    for s,v in zip(a.inputs,[w,x,y]):setin(m,s,v)
    return a.outputs[0]
def uv(m,source,tex,x,y):
    a=shader(m,'VectorMath',x,y);a.operation='MULTIPLY_ADD'
    link(m,source,a.inputs[0]);a.inputs[1].default_value=(1/6.4,1/3.2,0);a.inputs[2].default_value=(.5,.5,0)
    t=shader(m,'TexImage',x+185,y);t.image=tex;t.extension='EXTEND';link(m,a.outputs[0],t.inputs[0])
    return t.outputs[0]
def local(m,bias=0):
    pos=shader(m,'NewGeometry',-2140,1290).outputs['Position']
    if m in (leaf,stem):
        # On tall foliage, moisture is delivered through the stem. Sample
        # from the root (object origin) rather than ambient air at the tip.
        info=shader(m,'ObjectInfo',-2360,1940)
        loc=info.outputs['Location']
        length=shader(m,'VectorMath',-2100,1810);length.operation='LENGTH';link(m,loc,length.inputs[0])
        usesRoot=mathnode(m,'GREATER_THAN',length.outputs['Value'],.08,-1900,1850)
        pos=blend(m,usesRoot,pos,loc,-1712,1762)
    tex=uv(m,pos,fieldTex,-1560,1285)
    split=shader(m,'SeparateColor',-1390,1285);link(m,tex,split.inputs[0])
    f=shader(m,'MapRange',-1120,1250);f.interpolation_type='SMOOTHSTEP';f.clamp=True
    link(m,split.outputs[0],f.inputs[1]);link(m,split.outputs[1],f.inputs[2])
    key(f.inputs[0],'default_value',1,-bias/6)
    key(f.inputs[0],'default_value',300,(299/60-bias)/6)
    for fc in m.node_tree.animation_data.action.layers[0].strips[0].channelbags[0].fcurves:
        for pt in fc.keyframe_points:pt.interpolation='LINEAR'
    return mathnode(m,'MULTIPLY',split.outputs[2],f.outputs[0],-866,1225),pos
def hydrate(m,p,wet,dry,lag=0,rough=(.86,.37)):
    w,xyz=local(m,lag)
    link(m,blend(m,w,dry,wet,-451,678),p.inputs[0])
    link(m,mathnode(m,'ADD',rough[0],mathnode(m,'MULTIPLY',w,rough[1]-rough[0],-472,1062),-252,1064),p.inputs['Roughness'])
    return w
def rgb(*v):return (*v,1)
# The dormant palette retains olive patches and old straw. Dried fibres do
# not all spring back. Irregular recovery is tied to the local water front.
if not CLAY:
    lum=shader(leaf,'RGBToBW',-1280,510)
    link(leaf,vc.outputs[0],lum.inputs[0])
    tint1=blend(leaf,1,lum.outputs[0],rgb(1.145,.678,.237),-958,512,'MULTIPLY')
    tan=blend(leaf,.051,tint1,rgb(.294,.166,.055),-710,496,'ADD')
    hydrate(leaf,lp,vc.outputs[0],tan,.32,(.82,.38))
    hydrate(felt,fp,rgb(.027,.052,.006),rgb(.089,.039,.009))
    hydrate(stem,sp,rgb(.090,.196,.014),rgb(.184,.158,.041),.32)
    wp.inputs['Subsurface Weight'].default_value=.064
    wp.inputs['Subsurface Scale'].default_value=.009
    hydrate(white,wp,rgb(.97,.93,.811),rgb(.531,.397,.258),.54,(.65,.45))
    hydrate(gold,gp,rgb(.97,.389,.011),rgb(.414,.154,.012),.52)
    lp.inputs['Subsurface Weight'].default_value=.018
    lp.inputs['Subsurface Scale'].default_value=.008

def capsule():
    v=[];fs=[];steps=88
    outline=[]
    for sign in (1,-1):
        for j in range(steps+1):
            a=-pi/2+j*pi/steps
            outline.append((1.52*sign,cos(a)*sign,sin(a)*sign))
    k=len(outline)
    for i,(radius,z) in enumerate([(1.28,.013),(1.36,.03),(1.432,.112),(1.442,.225),(1.412,.306),(1.30,.37),(1.02,.402),(.5,.419)]):
        for x,dx,dy in outline:v.append((x+dx*radius,radius*dy,z))
        if i:
            for j in range(k):
                a=(i-1)*k+j;b=(i-1)*k+(j+1)%k;fs.append((a,b,b+k,a+k))
    fs.extend([tuple(reversed(range(k))),tuple(range(len(v)-k,len(v)))])
    return mesh('Pincushion   /   silhouette',v,fs,felt,bed)
if not CLAY:capsule()
def h(x,y):
    r=hypot(max(0,abs(x)-1.52),y)
    return .425-.037*r*r-.083*span(r,1.18,1.46)+.017*sin(8*x+cos(7*y))+.013*cos(11*y-4*x)
def hypot(x,y):return sqrt(x*x+y*y)
if not CLAY:
    # Each star grows from a separate point. Folded leaves taper into light tips.
    batches=[Batch() for _ in range(15)]
    def tuft(x,y,z,size,side=None):
        b=batches[max(0,min(14,int((x+3)*2.5)))]
        hue=sat(.44+.17*sin(x*5+2*y)+.14*cos(y*9+x*3)+U(-.31,.31))
        col=(.032+.227*hue*hue,.082+.329*hue,.006+.018*(1-hue))
        r=U(.69,1.24); col=tint(col,r)
        a=U(0,6.28);o=V((x,y,z))
        if side:
            N=V((side[0],side[1],U(.13,.66))).normalized()
        else:N=V((U(-.31,.31),U(-.27,.27),1)).normalized()
        u=N.cross(V((0,1,0))).normalized();v=N.cross(u)
        for j in range(9):
            a+=2.4;f=j/9
            d=u*cos(a)+v*sin(a);w=u*(-sin(a))+v*cos(a)
            l=size*U(.65,1.15)
            base=o+N*(.036*f)
            mid=base+(N*(.47+.15*f)+d*(.24-.17*f))*l
            tip=base+(N*(.43+.55*f)+d*(.62-.46*f))*l
            width=l*U(.081,.155)
            verts=[base,mid-w*width,mid+d*l*.065,mid+w*width,tip]
            b.add(verts,[(0,1,2),(2,1,4),(0,2,3),(3,2,4)],[tint(col,q) for q in (.16,.75,1.0,.69,1.32)])
            if side is None:
                for p,k in zip(verts,[0,.51,.51,.51,1]):
                    b.bent.append((p.x+.064*k,p.y-.043*k,p.z-l*.33*k))
            else:b.bent.extend(verts)
    for _ in range(5800):
        x=U(-2.99,2.99);y=U(-1.467,1.467)
        if hypot(max(0,abs(x)-1.52),y)>1.456:continue
        tuft(x,y,h(x,y)-.021,U(.089,.179))
    for _ in range(1620):
        a=U(0,2*pi)
        if rand()<.6:
            dx=cos(a);dy=sin(a);x=math.copysign(1.52,dx)+1.405*dx;y=dy*1.405
        else:
            dx=0;dy=choice([-1,1]);x=U(-1.52,1.52);y=dy*1.405
        tuft(x,y,U(.04,.275),U(.077,.146),(dx,dy))
    for i,b in enumerate(batches):
        o=b.make('Moss   /   %02d'%(i+1),leaf,bed)
        o.shape_key_add(name='Rest')
        sk=o.shape_key_add(name='Under the drop');sk.data.foreach_set('co',np.asarray(b.bent,np.float32).ravel())
        xx=-2.8+i*.4
        for f in range(1,N+2,3):
            
            t=(f-1)/60
            dry=1-span(t,.32+max(0,(xx+2.3)*.355),1.49+max(0,(xx+2.3)*.355))
            key(sk,'value',f,max(dry,.94*(1-span(abs(motion(t)[2]-xx),.24,1.17))))
        del b
    batches.clear()
def shoot(name,pts,radius,material,parent):
    c=bpy.data.curves.new(name,'CURVE');c.dimensions='3D';c.resolution_u=4
    c.bevel_depth=radius;c.bevel_resolution=2
    sp=c.splines.new('BEZIER');sp.bezier_points.add(len(pts)-1)
    for p,co in zip(sp.bezier_points,pts):
        p.co=co;p.handle_left_type=p.handle_right_type='AUTO'
    ob=put(bpy.data.objects.new(name,c),garden);c.materials.append(material);ob.parent=parent
def sprig(n,x,y,flower=False):
    ob=put(bpy.data.objects.new(n,None),garden);ob.location=(x,y,h(x,y)-.015)
    ob.empty_display_size=.05;phase=U(-pi,pi)
    entry,rise,amount=uptake(x,y)
    # Keep each root anchored. Give the stem time to recover once the
    # trailing edge of the drop has cleared the crown.
    clear=next((i/60 for i in range(126) if motion(i/60)[2]-x>sqrt(max(0,1.03**2-(y+.131)**2))),.21)
    lag=U(.52,1.01) if flower else U(.15,.51)
    start=max(entry+.18,clear)+lag
    duration=U(1.12,1.66) if flower else U(.81,1.58)
    strength=span(amount,.03,.50)
    ob['start']=start;ob['duration']=duration;ob['strength']=strength
    for f in range(1,N+1,3):
        t=(f-1)/60;beat=span(t,start,start+duration)*strength
        k,d,cx,_,speed,land,ring=motion(t)
        press=1-span(hypot(cx-x,y+.131),.62,1.31)
        gust=sin(t*3.26+phase)+.38*sin(t*6.8-phase)
        relax=beat*(1-beat)*.4
        key(ob,'rotation_euler',f,(.044*gust-.27*press+.46*(1-beat)*sin(phase),.035*gust+.46*(1-beat)*cos(phase)+.28*press+.099*relax,.047*gust))
        w=.73+.27*beat if not flower else 1
        key(ob,'scale',f,(w,w,(.70+.30*beat)*(1-.73*press)))
    return ob

def blade(b,o,D,B,up,width,col,arch=.1):
    vs=[];fs=[];cs=[]
    for i in range(8):
        f=i/7;wide=width*(max(.002,sin(pi*f)))**.69
        center=o+D*f+up*(sin(f*pi)*arch)
        for side in (-1,0,1):
            p=center+B*(wide*side)+up*(abs(side)*.18*wide)
            vs.append(p);cs.append(tint(col,(.66+.5*f)*(1 if side else 1.32)))
        if i:
            for a in [i*3-3,i*3-2]:fs.append((a,a+1,a+4,a+3))
    b.add(vs,fs,cs)
def fern(x,y,az,l):
    par=sprig('Fern   /   new growth',x,y)
    d=V((cos(az),sin(az),0));b=V((-sin(az),cos(az),0));up=V((0,0,1))
    def mid(t):return d*(t*l)+up*l*(.98*t-.50*t*t+.09)
    shoot('Rachis',[mid(j/5) for j in range(6)],.008,stem,par)
    shapes=Batch()
    for j in range(8):
        f=.13+j*.10
        for sign in [1,-1]:
            length=(.18+.06*sin(pi*f))*(1-.77*f**3)*l
            C=tint((.111,.325,.013),U(.6,1.3))
            blade(shapes,mid(f+sign*.015),((b*sign+.63*d+up*U(.11,.66))*length),
                  (d-.57*b*sign).normalized(),up,l*.051*(1-f**2),C,.025)
    blade(shapes,mid(.87),(d+up*.2)*l*.23,b,up,l*.045,C,.024)
    shapes.make('Pinnae',leaf,garden).parent=par
if not CLAY:
    for x,y,az,l in [(-1.7,.78,1.78,.90),(-1.55,.71,.97,.84),(-1.5,.86,.3,.78),(-2.19,.57,2.7,.7),(-2.1,.8,2.21,.75),(.27,1.02,1.2,.6),(.35,.93,.48,.46),(2.09,.74,1.2,.53),(2.16,.65,.4,.51),(-.78,-1.09,-2.7,.54),(-.79,-1.02,-1.73,.38)]:
        fern(x,y,az,l)
    for x,y,az,size in [(-2.41,.26,2.9,.38),(-1.96,.93,1.42,.32),(-.96,.93,.8,.25),(-.38,-.82,-1.7,.18),(1.41,.92,1.5,.34),(2.49,.04,.15,.29),(.91,-.86,-.9,.28),(-1.98,-.82,-1.9,.21),(.16,.52,.6,.22),(-.53,.23,.87,.21)]:
        par=sprig('Wood sorrel',x,y)
        cl=Batch()
        for i in range(7):
            a=az+2.4*i;l=size*U(.6,1.17)
            blade(cl,V((0,0,.099)),V((cos(a)*l,sin(a)*l,U(.05,.22))),V((-sin(a),cos(a),0)),V((0,0,1)),l*.214,tint((.044,.27,.014),U(.57,1.09)),.088)
        cl.make('Leaves',leaf,garden).parent=par
    
def sphere(name,loc,sc,mat,col=dew,seg=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg,ring_count=max(8,seg//2),radius=1,location=loc)
    o=move(bpy.context.object,col);o.name=name;o.scale=sc;o.data.materials.append(mat)
    for f in o.data.polygons:f.use_smooth=True
    return o
def daisy(x,y,r,height,tilt):
    root=sprig('Daisy   /   bloom',x,y,True)
    D=V((U(-.1,.1),U(-.02,.07),height));N=V((tilt,-U(.22,.77),1)).normalized()
    A=N.cross(V((0,-1,0))).normalized();B=N.cross(A)
    shoot('Pedicel',[(0,0,0),(.035,-.03,height*.54),D],.013,stem,root)
    petals=Batch();count=choice([12,13,15])
    for i in range(count):
        a=(i+rand()*.15)*pi*2/count
        d=A*cos(a)+B*sin(a);b=-A*sin(a)+B*cos(a)
        size=U(.83,1.09)*r;fall=U(-.12,.195)
        vs=[];fs=[]
        for j in range(9):
            t=j/8;dist=(.11+.89*t)*size
            w=r*.166*(sin(t*pi*.996)**.42)*(.51+.66*t)
            for a1 in range(5):
                side=(a1-2)*.5
                vs.append(D+d*dist+b*w*side+N*(r*(.14*sin(pi*t)+fall*t+.061*side*side*t+.014*cos(side*9)*t)))
                if j and a1:
                    k=j*5+a1;fs.append((k-6,k-1,k,k-5))
        petals.add(vs,fs)
    headgroup=put(bpy.data.objects.new('Bending neck',None),garden)
    headgroup.location=D;headgroup.parent=root
    pet=petals.make('Silk petals',white,garden)
    pet.parent=headgroup;pet.location=-D
    pet.shape_key_add(name='Open')
    curl=pet.shape_key_add(name='Involute')
    for p in curl.data:
        vec=p.co-D;u=sat(vec.length/r)
        p.co=D+vec*(1-.24*u)+N*(.56*r*u**2)
    for f in range(1,301,3):
        t=(f-1)/60
        w=span(t,root['start'],root['start']+root['duration'])*root['strength']
        key(headgroup,'rotation_euler',f,(1.05*(1-w),tilt*.51*(1-w),0))
        key(curl,'value',f,1-w)
    head=sphere('Pollen cushion',D+N*.018,(r*.279,r*.279,r*.208),gold,garden,24)
    head.rotation_euler=N.to_track_quat('Z','Y').to_euler();head.parent=headgroup;head.location-=D
    florets=Batch()
    for i in range(66):
        t=sqrt(i/66);a=i*2.4
        p=D+N*(.023+r*.20*sqrt(1-t*t))+r*.279*t*(A*cos(a)+B*sin(a))
        rr=r*.039;florets.add([p+u*rr for u in [A,B,-A,-B,N*1.75]],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)])
    pollen=florets.make('Anthers',gold,garden);pollen.parent=headgroup;pollen.location=-D
if not CLAY:
    for data in [(-2.404,.579,.241,.615,-.24),(-1.826,.948,.187,.567,.39),(-2.668,.096,.129,.37,-.43),(-1.356,.937,.113,.38,.25),(-1.941,-1.134,.133,.473,.23),(-.357,.914,.165,.448,-.11),(.085,1.061,.092,.31,.21),(-.693,-1.19,.108,.43,-.26)]:daisy(*data)
else:
    exec(compile((HERE/'clay.py').read_text(),str(HERE/'clay.py'),'exec'))
# A closed spherical cap with a contact patch. A
# linear shear has determinant 1. Independent X/Y radii and reciprocal Z
# make the occupied volume track the simulated remaining water budget.
res=160;v=[];fs=[]
for j in range(81):
    lat=math.asin(-.55)+(pi/2-.0001-math.asin(-.55))*j/80
    for i in range(res):
        a=2*pi*i/res
        v.append((cos(lat)*cos(a),cos(lat)*sin(a),sin(lat)+.55))
        if j:
            k=j*res+i;l=j*res+(i+1)%res
            fs.append((k-res,l-res,l,k))
topface=tuple(range(len(v)-res,len(v)))
if CLAY:
    # Round only the lower meniscus. The outer lip clears the raised
    # shoulders of the clay. The central patch lies against the plate tops.
    prev=0
    for frac,dz in [(.988,-.012),(.962,-.026),(.912,-.044),(.85,-.061),(.76,-.069),(.62,-.072)]:
        row=len(v)
        for i in range(res):
            x,y,z=v[i];v.append((x*frac,y*frac,dz))
            j=(i+1)%res
            fs.append((row+i,row+j,prev+j,prev+i))
        prev=row
    fs.extend((tuple(reversed(range(prev,prev+res))),topface))
else:fs.extend([tuple(reversed(range(res))),topface])
hero=mesh('Dew   /   thumb',v,fs,water,dew)
hero.data.polygons[-2].use_smooth=False
for e in hero.data.edges:
    if not CLAY and max(e.vertices)<res:e.use_edge_sharp=True
volumeCorrection=1.
if CLAY:
    # Evaluate the complete mesh once so adding the curved underside
    # does not create any extra water.
    import bmesh
    bm=bmesh.new();bm.from_mesh(hero.data)
    volumeCorrection=math.pi*(2/3+.55-.55**3/3)/bm.calc_volume()
    bm.free()
hero.shape_key_add(name='Capillary')
lean=hero.shape_key_add(name='Inertia');lean.slider_min=-1
for v in lean.data:v.co.x+=.274*v.co.z
for i in range(N):
    t=i/60;k,d,x,p,v,l,r=motion(t)
    shrink=free[i]**(1/3)
    a=1.126*shrink*(1+.112*p+.109*v+.021*r)
    b=1.096*shrink*(1+.05*p-.035*v)
    height=volumeCorrection*.96*1.126*1.096*free[i]/(a*b)
    key(hero,'location',i+1,(x,-.131,.469 if CLAY else .471))
    key(hero,'scale',i+1,(a,b,height))
    key(lean,'value',i+1,-.37*sin(2*pi*sat((t-.31)/1.66))-.26*r)
# Micro-beads on the wet path are part of the deposited compartment.
for _ in range(56 if not CLAY else 19):
    x=U(-2.38,.15);y=U(-1.13,.75)
    start,peak,amount=uptake(x,y)
    if amount<.7 or (CLAY and ground(x,y)<.4):continue
    first=max(start+.19,.64+.38*(x+2.38))
    radius=U(.011,.041) if not CLAY else U(.009,.03)
    height=ground(x,y) if CLAY else h(x,y)+.095
    drop=sphere('Retained water',(x,y,height+.51*radius),(1,1,1),water,seg=16)
    for f,q in [(1,.0001),(int(60*first),.0001),(int(60*first)+11,radius),(300,.72*radius)]:
        key(drop,'scale',f,(q,q,q*.82))

# Light stage and specular flags
floor,p=newmat('Porcelain   /   warm white',(.815,.78,.738),.82)
bpy.ops.mesh.primitive_plane_add(size=200)
plane=move(bpy.context.object,studio);plane.name='Glazed plaster';plane.data.materials.append(floor)
s.world=bpy.data.worlds.new('Overcast window');s.world.use_nodes=True
sky=s.world.node_tree.nodes.get('Background')
sky.inputs[0].default_value=(.73,.84,1,1);sky.inputs[1].default_value=.34
def look(o,target):o.rotation_euler=(V(target)-o.location).to_track_quat('-Z','Y').to_euler()
def light(name,pos,size,power,col=(1,.97,.90),aspect=1):
    l=bpy.data.lights.new(name,'AREA');l.shape='RECTANGLE';l.size=size;l.size_y=size*aspect;l.energy=power;l.color=col
    o=put(bpy.data.objects.new(name,l),studio);o.location=pos;look(o,(0,0,.5));return o
light('Softbox   /   window',(-3.7,-4.7,7.9),4.1,640,aspect=.58)
light('Cool edge',(5.2,1.25,5.3),1.2,250,(.84,.93,1),3.2)
sun=light('Sunrise',(-3.9,3.7,5.7),1.48,670,(1,.82,.46))
for i in range(0,N+1,5):key(sun.data,'energy',1+i,220+470*on(i/60))
light('Soft lift',(1,-6,2.2),4,40,(.92,.95,1),.75)
def flag(name,pos,w,h,col,strength):
    m,p=newmat(name,col,.5)
    p.inputs['Emission Color'].default_value=(*col,1);p.inputs['Emission Strength'].default_value=strength
    bpy.ops.mesh.primitive_plane_add(size=2,location=pos)
    a=move(bpy.context.object,studio);a.scale=(w/2,h/2,1);look(a,(0,0,1))
    a.name=name;a.data.materials.append(m)
    a.visible_camera=False;a.visible_shadow=False;a.visible_diffuse=False;a.visible_transmission=False
flag('Negative fill left',(-5,-1,2.2),3,5,(.002,.003,.002),0)
flag('Negative fill right',(5,-1,2),4,4,(.002,.003,.002),0)
flag('Left strip',(-4.6,-2.2,3),.22,3,(1,1,1),3)
flag('Sun stripe',(-3.6,-3.9,5.1),.71,1.46,(1,1,1),17)
flag('Eye light',(2,-3.4,3.9),.87,.15,(1,1,1),12)
flag('Lower fill',(0,-4.5,.45),7,2,(.001,.001,.001),0)
flag('Skylight',(0,4.1,4.8),4.5,.36,(1,1,1),3)
cam=put(bpy.data.objects.new('Macro   /   85',bpy.data.cameras.new('Macro')),studio)
cam.location=(0,-7,13.9);look(cam,(0,0,.63));cam.data.type='ORTHO';cam.data.ortho_scale=7.12
s.camera=cam
# Local caustic texture. Animated coordinate frame follows the contact patch.
def caustic(m,bsdf,name,size,offset,color,brightness):
    nt=m.node_tree
    def add(typ,x,y):
        n=nt.nodes.new(typ);n.location=(x,y);return n
    def connect(a,b):nt.links.new(a,b)
    def mathop(typ,a,b,x,y):
        n=add('ShaderNodeMath',x,y);n.operation=typ
        connect(a,n.inputs[0])
        if isinstance(b,(float,int)):n.inputs[1].default_value=b
        else:connect(b,n.inputs[1])
        return n.outputs[0]
    point=put(bpy.data.objects.new(name,None),studio);point.empty_display_size=.04
    point.scale=size
    uv=add('ShaderNodeTexCoord',-1700,-220);uv.object=point
    L=add('ShaderNodeVectorMath',-1420,-210);L.operation='LENGTH';connect(uv.outputs['Object'],L.inputs[0])
    grad=add('ShaderNodeMapRange',-1140,-210);grad.interpolation_type='SMOOTHSTEP'
    grad.inputs[1].default_value=.08;grad.inputs[2].default_value=1
    grad.inputs[3].default_value=1;grad.inputs[4].default_value=0;connect(L.outputs[1],grad.inputs[0])
    grain=add('ShaderNodeTexNoise',-1420,-520);grain.inputs['Scale'].default_value=4;grain.inputs['Detail'].default_value=2
    connect(uv.outputs['Object'],grain.inputs[0])
    weight=mathop('POWER',grain.outputs[0],4,-1070,-490)
    gain=mathop('MULTIPLY',weight,11,-900,-460)
    bias=mathop('ADD',gain,.18,-700,-470)
    result=mathop('MULTIPLY',grad.outputs[0],bias,-526,-260)
    amount=add('ShaderNodeMath',-284,-250);amount.operation='MULTIPLY'
    connect(result,amount.inputs[0])
    bsdf.inputs['Emission Color'].default_value=(*color,1)
    connect(amount.outputs[0],bsdf.inputs['Emission Strength'])
    for i in range(0,N+1,3):
        t=i/60;x=motion(t)[2]
        key(point,'location',i+1,(x+offset[0],offset[1],offset[2]))
        key(amount.inputs[1],'default_value',i+1,brightness*(.12+.88*on(t)))
caustic(floor,p,'Amber pool',(.75,.45,.5),(.65,-1.44,0),(1,.86,.49),.92)
if not CLAY:caustic(leaf,lp,'Dappled light',(.73,.67,.67),(.44,-.74,.54),(.64,.97,.058),.37)

for a,b in [(1,'Dormant'),(20,'Slide'),(69,'Wick'),(120,'Settle'),(206,'Revive'),(300,'Rest')]:s.timeline_markers.new(b,frame=a)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='MATERIAL'
s.frame_set(239)
bpy.ops.object.select_all(action='DESELECT');hero.select_set(True);bpy.context.view_layer.objects.active=hero
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Dew.blend'),compress=True)
print('Dew ready',len(s.objects))
