"""Satin 05. Generate an editable, self-contained Blender macro shot."""
import bpy,os,sys,math,random,json
import numpy as np
from math import sin,cos,pi,sqrt,exp,hypot
from mathutils import Vector as V, Matrix
from pathlib import Path
root=Path(__file__).resolve().parent
s=bpy.context.scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
random.seed(513)
U=random.uniform
T=2*pi
def clip(x):return max(0,min(1,x))
def soft(a,b,x):
    t=clip((x-a)/(b-a))
    return t*t*(3-2*t)
def pulse(x,a,b):return exp(-((x-a)/b)**2)
def key(o,k,v,f):
    setattr(o,k,v);o.keyframe_insert(data_path=k, frame=f)
def collect(n):
    c=bpy.data.collections.new(n);s.collection.children.link(c);return c
linen=collect('01   Flax / plain weave')
silk=collect('02   Satin / 25 stitches')
tool=collect('03   Steel / punch needle')
label=collect('04   Progress / tabular figures')
setc=collect('05   Tabletop / soft boxes')
def obj(n,m,c):
    o=bpy.data.objects.new(n,m);c.objects.link(o);return o
def mesh(n,v,f,m,c,smooth=True):
    d=bpy.data.meshes.new(n);d.from_pydata(v,[],f);d.update()
    o=obj(n,d,c)
    for a in m if type(m)==list else [m]:d.materials.append(a)
    if smooth:d.polygons.foreach_set('use_smooth',np.ones(len(d.polygons),dtype=bool))
    return o
def mat(n,col,r=.58,metal=0,sheen=0,grain=None):
    m=bpy.data.materials.new(n);m.use_nodes=True;m.diffuse_color=(*col,1)
    nt=m.node_tree;p=nt.nodes.get('Principled BSDF')
    def setv(k,v):p.inputs[k].default_value=v
    setv('Base Color',m.diffuse_color);setv('Roughness',r);setv('Metallic',metal)
    if sheen:
        setv('Sheen Weight',sheen);setv('Sheen Tint',tuple(min(1,x**.5*.94+.05) for x in col)+(1,))
        setv('Sheen Roughness',.56)
    if grain:
        tex=nt.nodes.new('ShaderNodeTexCoord');tex.location=(-900,50)
        noise=nt.nodes.new('ShaderNodeTexNoise');noise.location=(-690,50);noise.inputs['Scale'].default_value=grain[0];noise.inputs['Detail'].default_value=2
        bump=nt.nodes.new('ShaderNodeBump');bump.location=(-410,50);bump.inputs['Strength'].default_value=grain[1];bump.inputs['Distance'].default_value=.012
        for a,b in [(tex.outputs['Object'],noise.inputs['Vector']),(noise.outputs['Fac'],bump.inputs['Height']),(bump.outputs['Normal'],p.inputs['Normal'])]:nt.links.new(a,b)
    return m
def ink(c,s):return tuple(v*s for v in c)
plaster=mat('Bone china',(.902,.853,.792),.79)
flax=mat('Pressed linen',(.45,.313,.186),.89,0,.19,(97,.42))
ivory=[mat('Linen / %d'%i,ink((.67,.517,.349),a),.72,0,.27,(119,.42)) for i,a in enumerate([.77,.94,1,1.13])]
trim=mat('Ivory cotton',(.83,.692,.474),.59,0,.32,(132,.31))
shade=mat('Punctures',(.064,.029,.011),.97)
cord=[mat('Carmine / %d'%i,ink((.456,.0036,.005),a),.47,0,.26,(72,.58)) for i,a in enumerate([.62,1,1.13])]
fine=mat('Loose filaments',(.88,.048,.018),.44,0,.2)
metal=mat('Polished surgical steel',(.38,.40,.43),.16,1)
etch=mat('Honed cutting edge',(.36,.374,.4),.26,.96)
inkmat=mat('Sepia numerals',(.070,.042,.028),.7)
# Geometry for both static threads and animated yarn, including the individual plies.
class Batch:
    def __init__(self):self.v=[];self.f=[];self.m=[]
    def tube(self,pts,rad,q=7,ix=0,ref=(1,0,0),flat=1):
        a=np.asarray(pts,dtype=float)
        d=np.gradient(a,axis=0);d/=np.maximum(1e-9,np.linalg.norm(d,axis=1,keepdims=True))
        b=np.cross(d,ref);b/=np.maximum(1e-9,np.linalg.norm(b,axis=1,keepdims=True))
        u=np.cross(b,d)
        ang=np.arange(q)*T/q
        r=np.broadcast_to(rad,len(a))[:,None,None]
        verts=a[:,None,:]+r*(np.cos(ang)[None,:,None]*u[:,None,:]+flat*np.sin(ang)[None,:,None]*b[:,None,:])
        i=len(self.v)
        self.v.extend(verts.reshape(-1,3).tolist())
        for j in range(0,(len(a)-1)*q,q):
            for k in range(q):
                x=i+j+k;y=i+j+(k+1)%q;self.f.append((x,y,y+q,x+q))
        self.m.extend([ix]*((len(a)-1)*q))
    def make(self,name,m,c):
        o=mesh(name,self.v,self.f,m,c)
        if max(self.m)>0:o.data.polygons.foreach_set('material_index',np.asarray(self.m,dtype=np.int32))
        return o
def morph(o,poses):
    o.shape_key_add(name='Basis')
    for j,(f,vs) in enumerate(poses):
        k=o.shape_key_add(name='Pose %03d'%f,from_mix=False)
        k.data.foreach_set('co',np.asarray(vs,dtype=np.float32).reshape(-1))
        if j:key(k,'value',0,poses[j-1][0])
        key(k,'value',1,f)
        if j+1<len(poses):key(k,'value',0,poses[j+1][0])
# 25 satin stitches. Long beats keep the full up / turn / down / draw.
N=25; pitch=.244
held={0:102,1:66,15:84,23:60,24:96}
dur=[held.get(i,6) for i in range(N)]
starts=[1+sum(dur[:j]) for j in range(N+1)]
end=starts[-1];frames=sum(dur)+12
X=[(i-(N-1)/2)*pitch for i in range(N)]
def edge(i):return .382-.111*(i==0 or i==N-1)
def half(t):return .032*t
def side(i):return 1 if i<=17 else -1
def knots(i):
    return V((X[i]+.032,edge(i),.352)),V((X[i]-.032,-edge(i),.352))
def phase(f):
    i=max(0,min(N-1,sum(f>=x for x in starts)-1))
    return i,clip((f-starts[i])/dur[i])
def pose(i,p):
    # T is the point, E is the eye. During entry or exit, translation is
    # strictly along the shaft through one fixed hole, without lateral drift.
    A,B=knots(i);D=side(i);length=2.19
    P=V((D*.275,.25,.925)).normalized()
    Q=V((-D*.40,-.27,-.87)).normalized()
    # tip -> eye direction during the aerial turn
    theta=pi*soft(.251,.529,p)
    v=(-P*cos(theta)+V((D*.99,.10,0))*sin(theta)+(-Q-P)*soft(.25,.53,p)).normalized()
    if p<.251:
        tip=A+P*(-.33+(length+1.18)*soft(0,.251,p))
        E=tip-P*length
    elif p<.529:
        t=soft(.251,.529,p)
        # Shift the centre of mass in a continuous arch, only turning
        # after even the trailing end of the needle has cleared the cloth.
        C=(A+P*(.85+length*.5)).lerp(B-Q*(.33+length*.5),t)
        C+=V((D*.14,-.16,.55))*sin(pi*t)
        E=C+v*length*.5;tip=E-v*length
    else:
        tip=B+Q*(-.33+(length+1.56)*soft(.529,.813,p))
        E=tip-Q*length
    v=(E-tip).normalized()
    # Keep the eye visible through the turn.
    front=V((0,-.842,.54))
    u=front.cross(v).normalized()
    rot=Matrix((u,v.cross(u),v)).transposed()
    return tip,E,rot
(root/'timing.json').write_text(json.dumps(dict(n=frames,starts=starts,dur=dur,held=list(held))))
# Rounded stuffed fabric slab, perimeter piping and top plain weave.
L=2.817;R=.845;H=.359
def roundxy(u,r):
    a=(u%1)*(4*L+T*r)
    if a<2*L:return -L+a,-r
    a-=2*L
    if a<pi*r:return L+r*sin(a/r),-r*cos(a/r)
    a-=pi*r
    if a<2*L:return L-a,r
    a-=2*L
    return -L-r*sin(a/r),r*cos(a/r)
def gap(x,y):return hypot(max(0,abs(x)-L),y)
def hole(x,y):
    i=max(0,min(N-1,round(x/pitch+(N-1)/2)))
    return hypot(x-X[i]-half(1 if y>0 else -1),abs(y)-edge(i))
def ht(x,y):
    d=gap(x,y)
    return H-.087*soft(.57,.847,d)**2+.013*sin(3.2*x+1.7*y)*cos(y*5.6)+.004*cos(7*x-2*y)-.103*exp(-(hole(x,y)/.09)**2)
ring=320
v=[];faces=[]
for r,z in [(.709,.015),(.786,.034),(.827,.083),(.85,.157),(.852,.222),(.841,.263),(.823,.284)]+[(.80-.02*j,None) for j in range(40)]:
    j=len(v)
    for k in range(ring):
        x,y=roundxy(k/ring,r)
        v.append((x,y,ht(x,y)-.021 if z==None else z))
        a=j+k;b=j+(k+1)%ring
        if j:faces.append((a-ring,b-ring,b,a))
faces.append(tuple(range(len(v)-ring,len(v))))
faces.append(tuple(reversed(range(ring))))
slab=mesh('Cushion / canvas',v,faces,flax,linen)
# Warp and weft physically pass over and under one another, slightly uneven yarn diameters.
def weave():
    threads=Batch();step=.052
    for vert in [False,True]:
        lim=70 if vert else 16
        for k in range(-lim,lim+1):
            w=k*step+U(-.003,.003)
            extent=sqrt(max(0,.831**2-max(0,abs(w)-L)**2)) if vert else L+sqrt(max(0,.831**2-w*w))
            if abs(w)>.828 and not vert:continue
            if extent<.01:continue
            count=int(2*extent/step*2.5)+1
            pts=[];sizes=[]
            for u in np.linspace(-extent,extent,count):
                x,y=(w,u) if vert else (u,w)
                z=ht(x,y)+(-1 if vert else 1)*.013*cos(pi*(k+u/step))+U(-.0024,.0024)
                pts.append((x,y,z));sizes.append(.025*U(.92,1.1))
            threads.tube(pts,sizes,6,random.choice([0,1,1,2,2,2,3]),(1,0,0) if vert else (0,1,0),.65)
    return threads.make('Plain weave / crossing yarns',ivory,linen)
woven=weave()
def trimwork():
    b=Batch()
    for k in range(3):
        pts=[]
        for u in np.linspace(0,1,1201):
            a=2*pi*(u*93+k/3)
            x,y=roundxy(u,.728+.025*cos(a));pts.append((x,y,ht(x,y)+.043+.025*sin(a)))
        b.tube(pts,.028,7,1,(0,0,1))
    for i in range(99):
        pts=[]
        for t in np.linspace(0,1,13):
            x,y=roundxy((i+.083+.835*t)/99,.569+.006*sin(3*i))
            pts.append((x,y,ht(x,y)+.039-.102*(2*t-1)**6))
        b.tube(pts,.021,7,0,(0,0,1))
    for i in range(221):
        pts=[]
        for t in np.linspace(0,1,9):
            r=.799+.061*sin(t*pi*.81)
            x,y=roundxy((i+.39*t)/221,r)
            pts.append((x,y,.315-.23*t))
        b.tube(pts,.028,6,2,(1,1,0))
    return b.make('Bound edge / three-ply cord and backstitch',[trim,ivory[2],ivory[1]],linen)
bound=trimwork()
b=Batch()
for i,x0 in enumerate(X):
    for d in (-1,1):
        x=x0+d*.032;y=edge(i)*d;z=ht(x,y)
        b.tube([(x,y,z-.053),(x,y,z+.064),(x,y,z+.078)],[.031,.042,.001],16,0)
holes=b.make('Pilot holes',shade,linen)
# Bent short cotton flyaways.
b=Batch()
for i in range(1810):
    x=U(-3.61,3.61);y=U(-.824,.824)
    if gap(x,y)>.82:continue
    z=ht(x,y)+.012;dx=U(-.086,.086);dy=U(-.073,.073);dz=U(.024,.088)
    b.tube([(x,y,z),(x+dx*.4,y+dy*.4,z+dz*.88),(x+dx,y+dy,z+dz*.78)],[.0034,.0026,.0003],3,0,(0,1,0))
fuzz=b.make('Flax / nap',trim,linen)
# Local displacement cage compresses all layers of cloth together at the two contacts.
lat=bpy.data.lattices.new('Tension');lat.points_u=58;lat.points_v=15;lat.points_w=2
for ax in 'uvw':setattr(lat,'interpolation_type_'+ax,'KEY_BSPLINE')
cage=obj('Cloth / local give',lat,linen);cage.location=(0,0,.225)
ext=[max(abs(p.co[a]) for p in lat.points) for a in range(3)]
cage.scale=(3.81/ext[0],.96/ext[1],.28/ext[2])
for o in [slab,woven,bound,holes,fuzz]:
    mod=o.modifiers.new('Puncture and release','LATTICE');mod.object=cage
cage.shape_key_add(name='Rest')
for i in range(N):
    for d,p0 in [(1,.069),(-1,.59)]:
        k=cage.shape_key_add(name='Contact %02d %s'%(i+1,'back' if d==1 else 'front'),from_mix=False);k.slider_min=-.5
        for p,base in zip(k.data,lat.points):
            x,y,z=[base.co[j]*cage.scale[j] for j in range(3)]
            dx=x-X[i]-.032*d;dy=y-edge(i)*d
            a=exp(-((dx/.227)**2+(dy/.234)**2))*(1 if z>0 else .07)
            p.co.z-=.122*a/cage.scale.z
            p.co.y-=dy*.24*a/cage.scale.y
            p.co.x-=dx*.23*a/cage.scale.x
        if i in held:
            # A rising point tents the weave, a descending one dimples it.
            for u,w in ([(.0,0),(.055,-.57),(.12,0),(.195,-.27),(.25,0)] if d==1 else [(.515,0),(.592,.91),(.648,.12),(.737,.4),(.802,0),(.923,.36),(.99,0)]):
                key(k,'value',w,starts[i]+dur[i]*u)
        else:
            for u,w in [(0,0),(1,.48),(3,0)]:key(k,'value',w,starts[i]+u)
# Main needle, polished steel, oval milled opening and tapered point.
length=3.23
pivot=obj('Needle   /   action',None,tool)
# One steel blank: long honed tip, cylindrical middle, flattened swaged end.
# The eye is a THROUGH opening cut in the stock, not a wire loop.
profile=[(.00035,.00035,0),(.003,.003,.018),(.006,.006,.043),(.012,.012,.103),
    (.017,.017,.160),(.022,.022,.233),(.0246,.0246,.292),(.0259,.0259,.362),
    (.026,.026,.415),(.026,.026,1.814),(.0265,.026,1.868),(.028,.025,1.908),
    (.034,.023,1.963),(.044,.0214,2.018),(.048,.0204,2.069),(.048,.020,2.285),
    (.046,.020,2.314),(.041,.019,2.337),(.036,.018,2.346),(.025,.015,2.355),
    (.013,.010,2.359),(.005,.004,2.361)]
v=[];f=[];q=40
for j,(rx,ry,z) in enumerate(profile):
    for k in range(q):
        a=k*T/q
        v.append((rx*cos(a),ry*sin(a),z))
        if j:
            aa=q*j+k;bb=q*j+(k+1)%q;f.append((aa-q,bb-q,bb,aa))
f.extend([tuple(range(q-1,-1,-1)),tuple(range(len(v)-q,len(v)))])
needle=mesh('Needle   /   forged eye and tapered point',v,f,metal,tool)
# Rounded slot, with a tiny radius at the rim to catch a thin specular line.
v=[];f=[]
for y in [-.16,.16]:
    for j in range(48):
        a=T*j/48
        v.append((.021*cos(a),y,2.176+.118*sin(a)+.022*(1 if j<24 else -1)))
for i in range(48):
    a=i;b=(i+1)%48;f.append((a,a+48,b+48,b))
f.extend([tuple(range(48)),tuple(range(95,47,-1))])
cutter=mesh('Eye punch',v,f,metal,tool)
bpy.context.view_layer.objects.active=needle;needle.select_set(True)
cut=needle.modifiers.new('Pierce','BOOLEAN');cut.object=cutter;cut.operation='DIFFERENCE';cut.solver='EXACT'
bpy.ops.object.modifier_apply(modifier=cut.name)
bpy.data.objects.remove(cutter,do_unlink=True)
bev=needle.modifiers.new('Polished rim','BEVEL');bev.width=.0027;bev.segments=3;bev.limit_method='ANGLE';bev.angle_limit=.38
needle.parent=pivot
def visible(o,start,stop=None):
    for k in ('hide_render','hide_viewport'):
        if start>1:key(o,k,True,start-1)
        key(o,k,False,start)
        if stop:
            key(o,k,False,stop-1);key(o,k,True,stop)
# No second hole at the point. A short free end exits the far side of the eye.
def endstrand(i,p):
    # The unknotted end passes through the near side of the eye. Its length is
    # about one needle. Tangent integration keeps the hanging part inextensible.
    tip,E,rot=pose(i,p);D=side(i);A,B=knots(i)
    count=80;L=2.27
    a=np.linspace(0,1,count);u=a[:,None]
    left=soft(.711,.850,p)
    emerge=soft(.163,.348,p)
    # Early in the lift both strands emerge together through A. Separate them
    # as the eye goes higher and the cut end slips out of the same hole.
    start=A.copy();start.z=.216
    v0=(1-u)*np.asarray(E)+u*np.asarray(start)
    v0+=np.sin(pi*u)*np.array((D*.29,-.226,.042))*emerge
    # Smaller movements further down the tail respond later than the eye.
    local=p-.089*a
    exit=soft(.695,.709,p)
    origin=E.lerp(B,exit)
    arc=soft(.330,.499,p)
    theta=-1.87+2.23*np.clip((local-.278)/.24,0,1)
    theta+=.54*np.clip((local-.503)/.192,0,1)
    theta+=.59*np.sin(6.30*a+.4-12*p)-1.02*a
    theta+=.54*np.sin(a*3.72+1.10)*np.clip((local-.524)/.156,0,1)
    direction=np.stack([D*np.cos(theta),.39*np.sin(6.2*a-7.8*p)-.19,np.sin(theta)],axis=1)
    direction/=np.maximum(1.e-7,np.linalg.norm(direction,axis=1,keepdims=True))
    # Coax the free end just clear of the point as the needle comes down.
    cut=soft(.716,.853,p)
    delta=np.cumsum(direction,axis=0);delta-=delta[0].copy()
    v1=np.asarray(origin)+delta*(L/(count-1))*(1-cut)
    v1[:,2]=np.maximum(v1[:,2],.402+.03*np.sin(a*pi))
    v1[:,2]-=.22*soft(.831,.857,p)
    mix=soft(.276,.378,p)
    vs=(1-mix)*v0+mix*v1
    # Pull through the eye in its normal direction, then bend into the hanging strand.
    vs+=np.sin(np.pi*np.clip(u/.232,0,1))*np.asarray(rot@V((0,-.126,0)))*(1-exit)
    vs+=(1-u)**18*np.asarray(E-origin)*mix
    if p>.709:vs[0,:]=[B.x,B.y,.206]
    if p<.167:vs[:,2]-=.20*(1-soft(.13,.167,p))
    radius=(.31+.69*np.minimum(1,a*12))*(1-soft(.832,.858,p)*.992)
    # Wind three fine plies. Open the final few millimetres into a cut fringe.
    d=np.gradient(vs,axis=0);d/=np.maximum(1e-8,np.linalg.norm(d,axis=1,keepdims=True))
    v=np.cross(d,[0,1,0]);v/=np.maximum(1e-8,np.linalg.norm(v,axis=1,keepdims=True))
    w=np.cross(d,v)
    dist=np.cumsum(np.r_[0,np.linalg.norm(np.diff(vs,axis=0),axis=1)])
    b=Batch()
    for k in range(3):
        ang=T*(dist*2.1+k/3)
        off=v*np.cos(ang[:,None])+w*np.sin(ang[:,None])
        fly=(.021+.044*a**12)*radius
        b.tube(vs+off*fly[:,None],.024*(1-.898*a**19)*radius,7,k,(0,1,0))
    return b
def centerline(i,p):
    # Fixed A to moving E, then fixed A to B. The arch remains above
    # the fabric after the entire needle is already underneath.
    D=side(i);A,B=knots(i);tip,E,rot=pose(i,p)
    t=np.linspace(0,1,64);a=t[:,None]
    ea=soft(.13,.245,p)
    exit_z=soft(.691,.709,p)
    dest=E.lerp(B,exit_z)
    A.z=.239
    dest.z-=.112*soft(.704,.726,p)
    draw=soft(.756,.944,p)
    # Slack accumulates on the far side of the shaft as the eye travels down.
    slack=soft(.19,.50,p)
    arch=soft(.53,.752,p)
    over=soft(.225,.477,p)
    span=sin(pi*draw)
    # Broad elliptical bight. It is progressively pulled through B, while A stays put.
    turn=soft(.294,.546,p)
    u=a-.075*draw*np.sin(a*pi)
    g=np.sin(u*pi)
    v=(1-u)*np.array(A)+u*np.array(dest)
    spread=soft(.608,.765,p)
    v[:,0]-=D*(np.sin(pi*t)*(.289*turn+.282*spread)-.287*np.sin(T*t)*spread)
    v[:,1]+=.259*turn*g[:,0]+.14*spread*np.sin(T*t)
    v[:,2]+=g[:,0]*(.32*turn+.92*spread)+.052*spread*np.sin(T*t)
    # A gentle curve feeds the eye from behind, the short end appears on its other side.
    v+=((a**5)*(1-a)*12)*np.asarray(rot@V((0,.155,0)))*(1-exit_z)
    # Fully tensioned stitch. Taper into the two depressed holes.
    yy=edge(i)*(1-2*t)
    xx=X[i]+.032*(1-2*t)+.006*np.sin(t*pi)*sin(7*i)
    base=np.array([ht(x,y) for x,y in zip(xx,yy)])
    z=base+.114-.178*(2*t-1)**8
    final=np.stack([xx,yy,z],axis=1)
    v=v*(1-draw)+final*draw
    v[:,2]+=.045*pulse(p,.963,.015)*np.sin(t*pi)
    if p<.18:v[:,2]-=(1-soft(.135,.18,p))*.212
    return v
def yarn(i,p):
    pts=centerline(i,p)
    t=np.linspace(0,1,len(pts))
    d=np.gradient(pts,axis=0);d/=np.maximum(1e-8,np.linalg.norm(d,axis=1,keepdims=True))
    c=np.cross(d,[1,0,0]);c/=np.maximum(1e-8,np.linalg.norm(c,axis=1,keepdims=True))
    b=np.cross(c,d)
    dist=np.cumsum(np.r_[0,np.linalg.norm(np.diff(pts,axis=0),axis=1)])
    # Thicker laid silk than at the constriction in the needle eye.
    settle=soft(.80,.944,p)
    r=(.417+.583*settle)*(1-(.41-.17*settle)*(2*t-1)**8)
    r*=1-(1-soft(.68,.774,p))*.64*(t**18)
    twist=T*1.99*dist+i*.712
    out=Batch()
    for j in range(3):
        th=twist+T*j/3
        def offset(u):return (b*np.cos(u)[:,None]+c*np.sin(u)[:,None])*r[:,None]
        center=pts+offset(th)*.061
        out.tube(center,.070*r,9,j)
        for k in range(6):
            v=center+offset(th+(k-2.5)*.56)*(.068+.003*np.sin(23*t+2*k))[:,None]
            out.tube(v,.007*r,4,2 if k%2 else 0)
    for j in range(12):
        a=twist+j*2.4
        v=pts+offset(a)*(.12+.022*np.sin(13*t+5*j))[:,None]
        out.tube(v,.0036*r,3,j%3)
    return out
for i in range(N):
    f=starts[i];n=dur[i]
    o=yarn(i,1.).make('Floss   /   %02d   ·   %d%%'%(i+1,(i+1)*4),cord,silk)
    if i not in held:
        visible(o,f)
        continue
    # Store complete, independent poses at every camera exposure.
    last=None
    for j in range(round(n*.833)+1):
        p=j/n
        tip,E,rot=pose(i,p)
        pivot.rotation_mode='QUATERNION'
        q=rot.to_quaternion()
        if last and q.dot(last)<0:q.negate()
        key(pivot,'location',tip,f+j);key(pivot,'rotation_quaternion',q,f+j);last=q.copy()
    stop=f+round(.82*n)
    for part in (needle,):
        for k in ['hide_render','hide_viewport']:
            key(part,k,False,f);key(part,k,False,stop-1);key(part,k,True,stop)
    base=math.floor(.136*n)
    tail=endstrand(i,.5).make('Eye / free end %02d'%i,cord,tool)
    poses=[(f+j,endstrand(i,j/n).v) for j in range(base,round(n*.858)+1)]
    morph(tail,poses)
    visible(tail,f+base,poses[-1][0]+1)
    poses=[(f+j,yarn(i,j/n).v) for j in range(base,n+1)]
    morph(o,poses);visible(o,f+base)
# Percentage counter, true 3D type converted to outlines for portability.
def counter(txt):
    m=bpy.data.curves.new(txt,'FONT');m.body=txt;m.align_x='CENTER';m.align_y='CENTER'
    m.size=.736;m.space_character=1.075;m.resolution_u=12
    m.font=font;m.materials.append(inkmat)
    o=obj('Progress   /   '+txt,m,label)
    o.location=(0,-1.621,.205)
    o.rotation_euler.x=.57
    o.visible_shadow=False
    return o
font=bpy.data.fonts.load('/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf')
marks=[1]+[starts[i]+(round(.944*dur[i]) if i in held else 0) for i in range(N)]
for i,m in enumerate(marks):
    o=counter('%d%%'%(4*i))
    bpy.context.view_layer.update()
    geo=bpy.data.meshes.new_from_object(o)
    n=obj(o.name+' / outline',geo,label);n.location=o.location;n.rotation_euler=o.rotation_euler;n.visible_shadow=False
    bpy.data.objects.remove(o,do_unlink=True)
    o=n
    for k in ['hide_render','hide_viewport']:
        if i:key(o,k,True,m-1)
        key(o,k,False,m)
        if i<N:key(o,k,True,marks[i+1])
    if i==N:
        for v,f in [(1,m),(1.13,m+6),(1,m+17)]:key(o,'scale',(v,)*3,f)
# Studio.
plane=mesh('Warm paper',[(-50,-50,0),(50,-50,0),(50,50,0),(-50,50,0)],[(0,1,2,3)],plaster,setc)
def look(o,t):o.rotation_euler=(V(t)-o.location).to_track_quat('-Z','Y').to_euler()
def lamp(n,p,w,h,e,col):
    a=bpy.data.lights.new(n,'AREA');a.shape='RECTANGLE';a.size=w;a.size_y=h;a.color=col;a.energy=e
    o=obj(n,a,setc);o.location=p;look(o,(0,0,.37))
lamp('Window / key',(-4,2.7,6.3),3.3,2.2,745,(1,.893,.775))
lamp('Strip / soft fill',(4,-3,5.8),2.1,4.8,205,(.895,.949,1))
lamp('Strip / shaft',(-4,-4,2.7),1.2,3.2,68,(1,.964,.872))
s.world=bpy.data.worlds.new('Soft grey');s.world.use_nodes=True
sky=s.world.node_tree.nodes.get('Background');sky.inputs[0].default_value=(.84,.89,1,1);sky.inputs[1].default_value=.33
def card(n,p,w,h,ev):
    m=mat(n,(.006,.006,.006))
    a=m.node_tree.nodes.get('Principled BSDF')
    a.inputs['Emission Color'].default_value=(1,.98,.96,1);a.inputs['Emission Strength'].default_value=ev
    o=mesh(n,[(-w,-h,0),(w,-h,0),(w,h,0),(-w,h,0)],[(0,1,2,3)],m,setc)
    o.location=p;look(o,(0,0,1.8))
    o.visible_camera=False;o.visible_shadow=False;o.visible_diffuse=False
card('Black card',(0,-6,2),7,3.6,.008)
card('Edge highlight',(4,-5,1),.64,3,4)
card('Flag',(-6,1,1.5),3.8,4.1,.005)
card('Dark side',(6,1,1.5),3.8,4.1,.003)
card('Black rail',(0,7,2),8,2,.002)
card('Window reflection',(-6,-3.1,1),1,4,6)
camera=obj('Orthographic / 100mm',bpy.data.cameras.new('Macro'),setc)
center=V((0,.64,.43))
camera.location=center+V((0,-.54,.842))*15;look(camera,center)
camera.data.type='ORTHO';camera.data.ortho_scale=8.60;s.camera=camera
s.render.engine='CYCLES';s.render.fps=60;s.render.fps_base=1;s.frame_start=1;s.frame_end=frames
s.render.resolution_x=s.render.resolution_y=1080;s.render.resolution_percentage=100
s.cycles.samples=16;s.cycles.use_adaptive_sampling=False;s.cycles.use_denoising=True
s.cycles.max_bounces=3;s.cycles.diffuse_bounces=1;s.cycles.glossy_bounces=2;s.cycles.sample_clamp_indirect=3
s.cycles.seed=1520;s.cycles.use_animated_seed=False;s.render.image_settings.file_format='PNG'
s.render.image_settings.compression=14;s.render.filepath='//frames/'
s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast';s.view_settings.exposure=.09
s.unit_settings.system='METRIC';s.unit_settings.scale_length=.01
for i in [0,1,10,15,24,25]:s.timeline_markers.new(str(i*4)+'%',frame=marks[i])
for area in bpy.context.screen.areas:
    if area.type=='VIEW_3D':
        area.spaces.active.region_3d.view_perspective='CAMERA'
        area.spaces.active.overlay.show_overlays=False;area.spaces.active.shading.color_type='MATERIAL'
s.frame_set(starts[15]+46)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(root/'Satin.blend'),compress=True)
print('SAVED',len(s.objects),frames,starts,marks)
