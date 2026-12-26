"""Umbra. 5 s orthographic product loop. All shader maps are synthesized here."""
import bpy, math, numpy as np, sys, time, random
from pathlib import Path
from math import pi, cos, sin, exp, sqrt
from mathutils import Vector
ROOT=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
s=bpy.context.scene
s.name='07  /  Umbra'
s.render.engine='CYCLES'
s.render.resolution_x=s.render.resolution_y=1080
s.render.resolution_percentage=100
s.render.fps=60;s.render.fps_base=1
s.frame_start=1;s.frame_end=300
s.cycles.samples=5;s.cycles.use_adaptive_sampling=False;s.cycles.use_denoising=False
s.cycles.use_animated_seed=False;s.cycles.seed=473
s.cycles.max_bounces=2;s.cycles.transparent_max_bounces=10
s.render.image_settings.file_format='PNG';s.render.image_settings.compression=12
s.render.filepath='//frames/'
s.view_settings.view_transform='Standard'
s.render.filter_size=1.3
s.world=bpy.data.worlds.new('Black studio');s.world.color=(0,0,0)
rng=np.random.default_rng(78)
CAM=8.19;X=1.522;R=1.44;RAD=1.666
def group(n):
    c=bpy.data.collections.new(n);s.collection.children.link(c);return c
desk=group('01    •    Light and shade')
switch=group('02    •    Smoked glass')
sky=group('03    •    Sun and corona')
stone=group('04    •    Lunar relief')
lens=group('05    •    Diffraction')
def item(n,d,col):
    o=bpy.data.objects.new(n,d);col.objects.link(o);return o
def geo(n,c,v,faces,m,uv=None):
    d=bpy.data.meshes.new(n);d.from_pydata(v,[],faces);d.update()
    d.materials.append(m)
    if uv is not None:
        u=d.uv_layers.new(name='Map')
        indices=np.empty(len(d.loops),dtype=np.int32)
        d.loops.foreach_get('vertex_index',indices)
        u.data.foreach_set('uv',np.array(uv,dtype=np.float32)[indices].ravel())
    o=item(n,d,c)
    return o
def key(obj,path,v,f):
    setattr(obj,path,v);obj.keyframe_insert(data_path=path,frame=f)
def smooth(a,b,t):
    k=max(0.,min(1.,(t-a)/(b-a)));return k*k*(3-2*k)
def ease(k):
    return k**3*(10-15*k+6*k*k)
def anim(t):
    x=ease(smooth(.21,2.05,t)**.84)*(1-ease(smooth(3.05,4.87,t)**1.08))
    # Slow the last sliver, separating the flash of contact from still totality.
    x= .48*x+.52*smooth(.37,1.97,t)*(1-smooth(3.08,4.67,t))
    dusk=smooth(.18,.993,x)
    corona=smooth(.73,1,x)
    flash=exp(-((t-1.85)/.118)**2)+.67*exp(-((t-3.216)/.112)**2)
    return x,dusk,corona,flash
def channel(sock,fn):
    for f in range(1,302,2):
        t=(f-1)/60;key(sock,'default_value',fn(t,*anim(t)),f)
def plate(n,c,m,w,z,x=0,y=0):
    a=w/2
    o=geo(n,c,[(-a,-a,0),(a,-a,0),(a,a,0),(-a,a,0)],[(0,1,2,3)],m,[(0,0),(1,0),(1,1),(0,1)])
    o.location=(x,y,z)
    return o
def grid(n,width):
    u=np.linspace(-.5,.5,n,endpoint=False,dtype='f')+np.float32(.5/n)
    return np.meshgrid(u*width,u*width)
def noise(shape,k,ky=None):
    # Smooth value noise. No image sources, no external assets.
    h,w=shape;j=ky or k
    rnd=rng.random((j+1,k+1),dtype='f')
    u=np.linspace(0,k,w,endpoint=False,dtype='f');v=np.linspace(0,j,h,endpoint=False,dtype='f')
    a=u.astype('i');b=v.astype('i')
    u-=a;v-=b;u*=u*(3-2*u);v*=v*(3-2*v)
    y0=rnd[:,a]*(1-u)+rnd[:,a+1]*u
    return y0[b]*(1-v[:,None])+y0[b+1]*v[:,None]
def color(a,rgb):
    return np.asarray(a,dtype='f')[...,None]*np.array(rgb,dtype='f')
def im(n,arr):
    h,w=arr.shape[:2]
    img=bpy.data.images.new(n,width=w,height=h,alpha=False,float_buffer=True)
    img.colorspace_settings.name='Non-Color'
    data=np.ones((h,w,4),dtype='f');data[:,:,:3]=np.maximum(arr,0)
    img.pixels.foreach_set(data.ravel());img.update();img.pack()
    return img
def mat(name,A,B=None,fn=None,add=False):
    m=bpy.data.materials.new(name);m.use_nodes=True
    nt=m.node_tree;nt.nodes.clear()
    def make(k,x,y):
        o=nt.nodes.new('ShaderNode'+k);o.location=(x,y);return o
    def link(a,b):nt.links.new(a,b)
    def source(k,y):
        if isinstance(k,bpy.types.Image):
            n=make('TexImage',-720,y);n.image=k;n.interpolation='Linear'
        else:n=make('RGB',-680,y);n.outputs[0].default_value=(*k,1)
        return n.outputs[0]
    a=source(A,220)
    if B is not None:
        q=make('MixRGB',-350,100);link(a,q.inputs[1]);link(source(B,-110),q.inputs[2])
        channel(q.inputs[0],fn or (lambda t,x,d,c,f:d));a=q.outputs[0]
    glow=make('Emission',-70,60);link(a,glow.inputs[0])
    if fn and B is None:channel(glow.inputs[1],fn)
    output=make('OutputMaterial',430,60)
    if add:
        trans=make('BsdfTransparent',-60,-140);mix=make('AddShader',190,30)
        link(glow.outputs[0],mix.inputs[0]);link(trans.outputs[0],mix.inputs[1])
        link(mix.outputs[0],output.inputs[0])
    else:link(glow.outputs[0],output.inputs[0])
    m.diffuse_color=(.18,.16,.17,1)
    return m
cam=item('Camera  /  1:1',bpy.data.cameras.new('Axial'),desk)
cam.data.type='ORTHO';cam.data.ortho_scale=CAM;cam.location=(0,0,13);s.camera=cam
def sdf(x,y):return np.hypot(np.maximum(0,np.abs(x)-X),y)
def background():
    x,y=grid(960,CAM+.03)
    dust=(noise(x.shape,8)-.5)*.023+(noise(x.shape,138)-.5)*.004
    a=.846+.114*np.tanh((x+y*.9)*.46)-.0087*(x*x+y*y)+dust
    shade=np.maximum(sdf(x-.03,y+.172)-RAD,0)
    sh=np.exp(-shade*4.35)*.40+.14*np.exp(-shade*1.57)
    spread=np.exp(-.222*((x-X)**2+(y-.19)**2))
    day=color(a*(1-sh),(.928,.953,1))+color(spread,(.32,.069,-.091))
    night=color(.0023+.012*np.exp(-.10*((x+.77)**2+(y-1.87)**2))+.0013*dust,(.70,.815,1.09))
    night*=(1-sh*.94)[:,:,None]
    night+=color(spread,(.014,.009,.004))
    plate('Studio / cast shadow',desk,mat('Alabaster to slate',im('Dawn',day),im('Night',night)),CAM+.03,-.25)
background()
def pill():
    # Profiled capsule with concentric polished bevels; the map encodes the curved studio reflection.
    x,y=grid(1408,6.58);r=sdf(x,y);b=RAD-r
    nx=np.sign(x)*np.maximum(0,np.abs(x)-X)/(r+.0001);ny=y/(r+.0001)
    def g(center,width):return np.exp(-((b-center)/width)**2)
    line=(.28+.65*np.maximum(0,-nx*.55+ny*.89)**5+.36*nx**2+.36*ny**8)
    stripes=.25+.68*(.5+.5*np.cos(11*nx+3*ny+.29*x))**2
    warmth=np.exp(-.45*((x-X)**2+y*y))
    day=color(.369+.109*y+.031*x-.108*g(.124,.114)+.077*g(.26,.28),(.903,.928,.956))
    night=color(.0083+.0048*y+.0047*np.sin(.87*x+1.1*y)+.018*g(.08,.174),(.844,.97,1.2))
    night+=color(.045*warmth+.041*np.exp(-1.14*((x-X+.3)**2+(y+1.38)**2)),(1,.61,.25))
    day+=color(warmth,(.55,.168,-.054))
    for a,d in [(day,1),(night,.70)]:
        a*=np.maximum(.04,1-.93*g(.011,.022)-.76*g(.081,.018)-.32*g(.155,.041))[:,:,None]
        a+=color((.45*g(.036,.010)+.225*g(.058,.013)+.082*g(.126,.028))*line*stripes*d,(1,.93,.835))
        a+=color((.70*g(.040,.008)+.135*g(.105,.013))*np.clip(ny*.50+.82,0,1)*d*(.15+.85*stripes),(1,.95,.84))
        a+=color((g(.073,.043)+.32*g(.205,.090))*(.09+.34*nx**2)*(.25+.75*warmth)*d,(1,.73,.48))
        a+=color(.22*g(.108,.010)*np.maximum(-ny,0)**8*(.21+.79*stripes)*d,(1,.92,.79))
    night+=color((g(.041,.028)+g(.091,.067))*.36*np.exp(-((x-1.42)/1.14)**2),(1,.52,.18))
    m=mat('Polished glass edge',im('Warm track',day),im('Obsidian track',night))
    # A real rolled lip around the pill.
    vs=[];fs=[];q=160
    for j,(inset,z) in enumerate([(0,0),(.03,.069),(.056,.086),(.105,.068),(.19,.039),(.38,.038)]):
        for side in [1,-1]:
            for k in range(q+1):
                t=pi*k/q-pi*.5+(pi if side==-1 else 0)
                vs.append((side*X+(RAD-inset)*cos(t),(RAD-inset)*sin(t),z))
    n=(q+1)*2
    for j in range(5):
        for k in range(n):
            h=j*n+k;l=j*n+(k+1)%n;fs.append((h,l,l+n,h+n))
    fs.append(tuple(range(n*5,n*6)))
    o=geo('Toggle  /  rounded bezel',switch,vs,fs,m,[(x/6.58+.5,y/6.58+.5) for x,y,z in vs])
    o.data.materials[0].diffuse_color=(.095,.102,.131,1)
pill()
def crescent():
    # The new crescent is uncovered by the moving moon.
    r=.494;u=.247;v=.144;small=.464
    a=math.atan2(v,u);d=math.hypot(u,v)
    t=math.acos((r*r+d*d-small*small)/(2*d*r))
    end=math.atan2(r*sin(t),r*cos(t)-d)
    vs=[]
    for k in range(113):
        w=a+t+(2*pi-2*t)*k/112
        vs.append((r*cos(w)-X+.04,r*sin(w)+.015,.117))
    for k in range(1,112):
        w=a+2*pi-end-(2*pi-2*end)*k/112
        vs.append((u+small*cos(w)-X+.04,v+small*sin(w)+.015,.117))
    o=geo('Night mark / crescent',switch,vs,[tuple(range(len(vs)))],mat('Moonstone',(.76,.682,.543),(.975,.913,.775)))
    o.data.materials[0].diffuse_color=(1,.94,.78,1)
crescent()
def radial(a,n,rng):
    v=rng.random(n).astype('f')
    i=(a*(n/(2*pi)))%n;k=i.astype('i');t=i-k;t=t*t*(3-2*t)
    return v[k%n]*(1-t)+v[(k+1)%n]*t
def solar():
    x,y=grid(1200,7.85);r=np.hypot(x,y);a=np.arctan2(y,x)
    h=np.maximum(r-R,0);f=h/R
    # Wind swept filaments with turbulence on several angular scales.
    bent=a+.049*f*np.sin(8*a+.7)+.013*f*np.sin(21*a)+.009*np.sin(f*14+a*9)*f
    rays=np.zeros_like(r);large=radial(bent,17,rng)
    for n,w in [(49,.38),(152,.3),(439,.24),(1100,.16),(1931,.14)]:
        rays+=w*radial(bent,n,rng)
    plasma=np.maximum(.15,rays*1.73)**3*(.29+large**1.45)
    edge=1.7*np.exp(-h*62)+.46*np.exp(-h*14)
    wisps=np.exp(-h*(4.42+1.69*np.cos(a*2+.79)))*plasma
    fall=np.clip(1-(r-2.65)*.85,0,1)**2
    image=color((edge+.21*wisps+.148*np.exp(-h*3))*fall,(1,.776,.465))
    image+=color(.128*wisps*fall,(.7,.824,1))
    image+=color(np.exp(-h*15)*radial(a,145,rng)**5*.76,(1,.218,.039))
    corona=plate('Corona  /  streamers',sky,mat('Chromosphere',im('Coronal filaments',image),
        fn=lambda t,x,d,c,f:.088+c*(.86+.09*sin(2*pi*t/5))+.15*f,add=True),7.85,.211,X)
    for j in range(0,301,3):key(corona,'rotation_euler',(0,0,.043*sin(2*pi*j/300)),j+1)
    x,y=grid(880,2*R);r=np.hypot(x,y)/R
    granules=sum((noise(x.shape,k)-.5)*w for k,w in [(16,.078),(32,.080),(64,.084),(138,.11),(270,.15),(468,.23)])
    granules+=.13*noise(x.shape,20)*noise(x.shape,77)
    mu=np.maximum(0,1-r*r)**.47
    fire=color((.82+.32*mu+granules),(1.82,.556,.031))+color(mu**1.66*(1+granules),(1,.311,.48))
    fire+=color(1.24*np.exp(-((r-.995)/.018)**2),(1,.65,.38))
    radius=R*.994
    vs=[(radius*cos(i*2*pi/512),radius*sin(i*2*pi/512),.305) for i in range(512)]
    disk=geo('Sun  /  photosphere',sky,vs,[tuple(range(512))],mat('Sun / limb darkening',im('Granules',fire)),[(x/2/R+.5,y/2/R+.5) for x,y,z in vs])
    disk.location.x=X;disk.data.materials[0].diffuse_color=(1,.56,.086,1)
solar()
def moon():
    # Sphere mapped regolith and ray craters. Synthesize a terrain map in angular coordinates.
    h,w=768,1536
    H=sum((noise((h,w),k,k//2)-.5)*a for k,a in [(19,.9),(35,.51),(81,.32),(153,.21),(330,.147),(660,.122),(1366,.119)])
    fields=noise((h,w),13,7)*.45+noise((h,w),23,11)*.32+H*.23+noise((h,w),65,33)*.16
    albedo=.81+.183*H+.15*(noise((h,w),1260)-.5)-.49*np.clip((fields-.427)*8.5,0,1)
    for i in range(4950):
        y=int(rng.uniform(45,h-45));x=int(rng.uniform(w*.175,w*.82))
        r=1.25+min(28,1.25*(rng.pareto(1.38)))
        if i<7:x,y,r=[(822,554,16),(901,432,21),(628,457,17),(861,359,13),(768,223,19),(700,470,10),(980,308,11)][i]
        stretch=1/max(.42,sin(y*pi/h));o=r*1.85
        x0=max(0,int(x-o*stretch));y0=max(0,int(y-o));x1=min(w,int(x+o*stretch)+2);y1=min(h,int(y+o)+2)
        yy,xx=np.ogrid[y0:y1,x0:x1]
        z=np.hypot((xx-x)/stretch,yy-y)/r
        rim=np.exp(-((z-.926)/.148)**2)
        basin=-np.clip(1-(z/.95)**3,0,1)*.89+.46*rim
        H[y0:y1,x0:x1]+=basin*(r**.65)*rng.uniform(.081,.295)
        albedo[y0:y1,x0:x1]+=.145*rim+.055*np.exp(-(z/.64)**2)
    gy,gx=np.gradient(H)
    U,V=np.meshgrid(np.linspace(-pi,pi,w,dtype='f'),np.linspace(-pi/2,pi/2,h,dtype='f'))
    sx,sy,sz=np.sin(U)*np.cos(V),np.sin(V),np.cos(U)*np.cos(V)
    def lighting(x,y,z):
        q=x*sx+y*sy+z*sz
        diff=q-1.53*(gx*(x*np.cos(U)-z*np.sin(U))+gy*(y*np.cos(V)-np.sin(V)*(x*np.sin(U)+z*np.cos(U))))
        return np.clip(diff,0,1)*np.clip(6*q+1,0,1)
    keylight=lighting(.795,.362,.486)
    further=lighting(-.58,.695,.425)
    limb=np.clip(1-sz,0,1)
    day=color(albedo*(.069+.785*keylight+.112*further),(.96,.92,.867))+color(.09*limb**4,(1,.816,.65))
    night=color(albedo*(.0029+.012*keylight+.002*further),(.777,.799,.949))
    night+=color(.033*keylight*limb**3+.009*limb**6,(1,.774,.489))
    m=mat('Basalt  /  grazing light',im('Impact basins',day),im('Earthshine',night),lambda t,x,d,c,f:min(1,.705*d+.295*c))
    m.diffuse_color=(.087,.085,.08,1)
    nu,nv=400,200
    v=[];uv=[];faces=[]
    for j in range(nv+1):
        lat=pi*(j/nv-.5)
        for i in range(nu+1):
            u=2*pi*(i/nu-.5)
            r=R*(1+.0017*H[min(h-1,int(j*h/nv)),min(w-1,int(i*w/nu))])
            v.append((r*sin(u)*cos(lat),r*sin(lat),r*cos(u)*cos(lat)));uv.append((i/nu,j/nv))
            k=len(v)-1
            if i*j:faces.append((k-nu-2,k-nu-1,k,k-1))
    ball=geo('Moon  /  sliding thumb',stone,v,faces,m,uv)
    x,y=grid(560,4.55);r=np.hypot(x-.015,y+.059)
    # A shaped contact umbra that moves with the thumb.
    a=.64*np.exp(-np.maximum(0,r-R+.014)*18)+.14*np.exp(-np.maximum(0,r-R)*7)
    ma=mat('Contact shade',im('Shadow mask',color(1-a,(1,1,1))), (1,1,1),lambda t,x,d,c,f:c)
    nt=ma.node_tree;gl=next(n for n in nt.nodes if n.type=='EMISSION')
    tr=nt.nodes.new('ShaderNodeBsdfTransparent');tr.location=gl.location
    nt.links.new(gl.inputs[0].links[0].from_socket,tr.inputs[0]);nt.links.new(tr.outputs[0],next(n for n in nt.nodes if n.type=='OUTPUT_MATERIAL').inputs[0]);nt.nodes.remove(gl)
    sh=plate('Moon  /  soft contact',stone,ma,4.55,.176)
    for j in range(301):
        x=anim(j/60)[0];cx=X*(2*x-1)
        key(ball,'location',(cx,0,1.83),j+1);key(sh,'location',(cx,0,.176),j+1)
        key(ball,'rotation_euler',(0,.26*(x-1),-.046*(x-1)),j+1)
moon()
def optics():
    # Scatter at the very edge of the hot photosphere spills over the approaching moon.
    u,v=grid(768,6.6);r=np.hypot(u,v)
    b=.12*np.exp(-np.abs(r-R)*4.1)+.23*np.exp(-np.abs(r-R)*25)+.083*np.exp(-((r-R)/.91)**2)
    b*=np.clip(3.20-r,0,1)
    o=plate('Photosphere / halation',lens,mat('Veil',im('Honey light',color(b,(1,.549,.173))),fn=lambda t,x,d,c,f:1-smooth(.74,.998,x),add=True),6.6,.268,X)
    u,v=grid(860,5.4);rr=np.hypot(u,v);a=np.arctan2(v,u)
    # Polychromatic diamond ring, warm aureole and six fine diffraction spikes.
    s1=np.exp(-rr*7.8)*.50+np.exp(-rr*3.2)*.100+np.exp(-rr*1.98)*.043
    rays=np.zeros_like(rr)
    for i in range(6):
        t=pi*i/6+.24
        d=np.abs(u*cos(t)+v*sin(t))
        rays+=np.exp(-d/(.009+.018*rr))*np.exp(-rr*(3.16 if i%2 else 2.32))*(.56 if i%2 else 1.14)
    rays+=.54*radial(a,206,rng)**4*np.exp(-rr*4.1)
    col=color((rays+s1*2.13)*np.clip(2.59-rr,0,1),(1,.641,.273))+color(3.15*np.exp(-rr*rr/.0082),(1,.951,.818))
    for n,t0,a0,w,scale,power in [('Last light',1.858,1.178,.128,1,.99),('First light',3.19,.613,.11,.844,.74)]:
        o=plate(n,lens,mat(n,im(n,col),fn=lambda t,x,d,c,f:power*(exp(-((t-t0)/w)**2)+.155*exp(-((t-t0)/(.35))**2)),add=True),5.4*scale,3.62+.1*scale)
        for k in range(0,301,2):
            aa=a0+.075*sin(2*pi*(k/300-.17))
            key(o,'location',(X+R*cos(aa),R*sin(aa),3.62+.1*scale),k+1)
optics()
for f,n in [(1,'Day'),(70,'Transit'),(112,'Diamond'),(151,'Totality'),(193,'Sunrise'),(301,'Loop')]:
    s.timeline_markers.new(n,frame=f)
s.frame_set(112)
for a in bpy.context.screen.areas:
    if a.type=='VIEW_3D':
        a.spaces.active.region_3d.view_perspective='CAMERA'
        a.spaces.active.overlay.show_overlays=False;a.spaces.active.shading.color_type='MATERIAL'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT/'Umbra.blend'),compress=True)
print('Ready',len(bpy.data.objects),len(bpy.data.images))
