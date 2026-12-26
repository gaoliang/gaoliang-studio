"""Dew / 02. Generate the complete editable rig from an empty Blender scene."""
import bpy, math, random, os, sys
from pathlib import Path
from math import sin,cos,pi,exp,sqrt,atan2
from mathutils import Vector as V, Quaternion
from random import random as rand,uniform as U, choice
import numpy as np
random.seed(5231)
ROOT=Path(__file__).resolve().parent
s=bpy.context.scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
s.render.engine='CYCLES'
s.cycles.samples=40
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
s.unit_settings.scale_length=.01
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
# One full gesture per half cycle. Progress includes a short pre-load and a damped landing.
def motion(t):
    k=t%2.5; sign=1 if t%5<2.5 else -1
    go=span(k,.43,1.15)
    bounce=(.105*sin((k-1.08)*21)*exp(-max(0,k-1.08)*5.9)*span(k,1.075,1.15)*(1-span(k,1.93,2.13)))
    x=sign*(-1.47-.095*pulse(k,.405,.105)+2.94*go+bounce)
    press=pulse(k,.367,.093);speed=pulse(k,.79,.21)
    land=pulse(k,1.15,.072)
    ring=sin(26*(k-1.182))*exp(-max(0,k-1.18)*5.5)*span(k,1.18,1.24)*(1-span(k,2,2.35))
    return k,sign,x,press,speed,land,ring
def on(t):return span(t,.66,1.38)*(1-span(t,2.88,3.59))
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
glass.inputs['Color'].default_value=(.976,.997,1,1)
glass.inputs['Roughness'].default_value=.012;glass.inputs['IOR'].default_value=1.333
trans=node('ShaderNodeBsdfTransparent',-230,-30)
trans.inputs[0].default_value=(.36,.46,.28,1)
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
capsule()
def h(x,y):
    r=hypot(max(0,abs(x)-1.52),y)
    return .425-.037*r*r-.083*span(r,1.18,1.46)+.017*sin(8*x+cos(7*y))+.013*cos(11*y-4*x)
def hypot(x,y):return sqrt(x*x+y*y)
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
        t=(f-1)/60;k,d,x,*_=motion(t-.079)
        key(sk,'value',f,.94*(1-span(abs(x-xx),.24,1.17)))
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
    ob=put(bpy.data.objects.new(n,None),garden);ob.location=(x,y,h(x,y)-.045)
    ob.empty_display_size=.05;phase=U(-pi,pi)
    for f in range(1,N+2,3):
        t=(f-1)/60;beat=on(t);k,d,cx,_,speed,land,ring=motion(t-.08)
        press=(1-span(abs(cx-x),.18,1.34))*max(0,1-abs(y+.18)*.65)
        gust=sin(t*pi*2/5*2+phase)+.43*sin(t*pi*2/5*4-phase)
        key(ob,'rotation_euler',f,(-.54*press+.045*gust,-.2*press+.057*gust+d*(.32*speed+.17*ring),.095*gust))
        growth=.53+.47*beat if flower else .9+.10*beat
        key(ob,'scale',f,(growth,growth,growth*(1-.46*press)))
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
    petals=Batch();count=choice([10,11,12])
    for i in range(count):
        a=(i+rand()*.15)*pi*2/count
        d=A*cos(a)+B*sin(a);b=-A*sin(a)+B*cos(a)
        size=U(.88,1.04)*r;fall=U(-.12,.195)
        vs=[];fs=[]
        for j in range(9):
            t=j/8;dist=(.11+.89*t)*size
            w=r*.207*(sin(t*pi*.996)**.42)*(.5+.8*t)
            for a1 in range(5):
                side=(a1-2)*.5
                vs.append(D+d*dist+b*w*side+N*(r*(.14*sin(pi*t)+fall*t+.061*side*side*t+.014*cos(side*9)*t)))
                if j and a1:
                    k=j*5+a1;fs.append((k-6,k-1,k,k-5))
        petals.add(vs,fs)
    petals.make('Porcelain petals',white,garden).parent=root
    head=sphere('Pollen cushion',D+N*.018,(r*.343,r*.343,r*.208),gold,garden,24)
    head.rotation_euler=N.to_track_quat('Z','Y').to_euler();head.parent=root
    florets=Batch()
    for i in range(66):
        t=sqrt(i/66);a=i*2.4
        p=D+N*(.023+r*.20*sqrt(1-t*t))+r*.35*t*(A*cos(a)+B*sin(a))
        rr=r*.046;florets.add([p+u*rr for u in [A,B,-A,-B,N*1.75]],[(0,1,4),(1,2,4),(2,3,4),(3,0,4)])
    florets.make('Anthers',gold,garden).parent=root
for data in [(-2.20,.53,.279,.53,-.16),(-1.77,.69,.197,.40,.26),(-2.53,.25,.155,.31,-.4),(-1.09,.72,.126,.295,.25),(-2.28,-.07,.120,.27,.21),(.55,.93,.115,.30,-.17),(.81,1.07,.086,.255,.24)]:daisy(*data)
# The thumb is a closed, capillary-flattened droplet. A deformation key shears
# the top relative to its contact patch as its center of mass catches up.
hero=sphere('Dew   /   thumb',(0,0,0),(1,1,1),water,seg=128)
for v in hero.data.vertices:
    x,y,z=v.co
    v.co=(x*(1-.105*z),y*(1-.105*z),z*(1 if z>0 else (1-.185*z*z)))
hero.shape_key_add(name='Capillary')
lean=hero.shape_key_add(name='Inertia');lean.slider_min=-1
for v in lean.data:v.co.x+=.37*(v.co.z+.38)
for i in range(0,N+1,2):
    t=i/60;k,d,x,p,v,l,r=motion(t)
    a=1.137*(1+.144*p+.198*v-.095*l+.063*r)
    b=1.107*(1+.079*p-.093*v+.114*l+.033*r)
    height=1.02*1.137*1.107/(a*b)
    z=.39+height*.815+.10*v-.063*p-.028*l
    key(hero,'location',i+1,(x,-.323-.113*v+.071*l,z))
    key(hero,'scale',i+1,(a,b,height))
    key(lean,'value',i+1,d*(-.79*pulse(k,.595,.123)+.83*pulse(k,1.031,.115)-.59*r))
# Small tight beads and larger drops that are flung clear, then recaptured.
for i in range(126):
    x=U(-2.89,2.89);y=U(-1.4,1.4)
    if hypot(max(abs(x)-1.52,0),y)>1.38 or (abs(y+.19)<.87 and abs(x)>.78):continue
    r=.021+.075*rand()**2.3
    sphere('Mist',(x,y,h(x,y)+.128+r*.70),(r,r,r*.92),water)
for side in (-1,1):
    for j in range(9):
        radius=U(.043,.099) if j else .134
        o=sphere('Wake   /   bead',(0,0,0),(1,1,1),water,seg=24)
        a=U(.74,2.09);y=U(-1.18,.97);speed=U(.52,1.12)
        t0=1.023+U(-.056,.085)+(2.5 if side<0 else 0)
        for i in range(0,N+1,2):
            t=i/60;q=sat((t-t0)/speed)
            z=.49+sin(pi*q)*a
            x=side*(2.25+(.53+.067*j)*sin(pi*q)**.84)
            sc=.0001+radius*span(q,0,.13)*(1-span(q,.71,1))
            key(o,'location',i+1,(x,y*(.4+.75*sin(q*pi))-.13,z))
            key(o,'scale',i+1,(sc,sc,sc*(1+.5*abs(cos(pi*q)))))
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
caustic(floor,p,'Amber pool',(.75,.45,.5),(.79,-1.52,0),(1,.70,.14),2.15)
caustic(leaf,lp,'Dappled light',(.73,.67,.67),(.44,-.74,.54),(.64,.97,.058),.88)

for a,b in [(1,'Off'),(23,'Touch'),(48,'Move'),(70,'Land'),(124,'Morning'),(173,'Touch'),(198,'Move'),(220,'Land')]:s.timeline_markers.new(b,frame=a)
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False
        area.spaces.active.shading.color_type='MATERIAL'
s.frame_set(113)
bpy.ops.object.select_all(action='DESELECT');hero.select_set(True);bpy.context.view_layer.objects.active=hero
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Dew.blend'))
print('Dew ready',len(s.objects))
