"""The second set: erosion, cut clay, grain, articulated cotyledons.
The common builder calls this file in its own scene namespace."""
# A single field describes the height of the soil, the location of its cracks,
# the placement of intact seeds and the preferential pathways through the bed.
def top(x,y,d,label):
    lip=ramp((.11-d)/.10)
    cut=ramp((.028+.015*noise(x,y,3,332)+.009*noise(x,y,19,394)-d)/.028)
    rho=mask(x,y)
    return (.394+.235*label+.029*noise(x,y,3.6,95)+.017*noise(x,y,11,79)+
            .005*noise(x,y,48,171)+.014*lip-.104*cut-.016*ramp((.049-d)/.03)-.032*ramp((rho-1.29)/.15))
# Sample a continuous rectangle and bring the end caps round the corners.
nx=740;ny=360
gridy,gridx=np.mgrid[-1:1:complex(0,ny+1),-1:1:complex(0,nx+1)]
X=gridx*(1.52+1.432*np.sqrt(np.maximum(0,1-gridy**2)))
Y=gridy*1.432
dist,ids=cracks(X,Y)
Z=top(X,Y,dist,ids)
def ground(x,y):
    row=int(np.clip(round(ny*.5*(1+y/1.432)),0,ny))
    col=int(np.clip(round(nx*.5*(1+x/X[row,-1])),0,nx))
    return float(Z[row,col])
def soil_geometry():
    v=np.stack([X,Y,Z],axis=2).reshape((-1,3)).tolist()
    ids1=np.arange((nx+1)*(ny+1)).reshape((ny+1,nx+1))
    f=np.stack([ids1[:-1,:-1],ids1[:-1,1:],ids1[1:,1:],ids1[1:,:-1]],axis=2).reshape((-1,4)).tolist()
    edge=np.concatenate((ids1[0,:-1],ids1[:-1,-1],ids1[-1,:0:-1],ids1[:0:-1,0])).tolist()
    original=edge[:]
    for inset,z,retention in [(.009,.346,.88),(.024,.254,.65),(.048,.142,.41),(.096,.049,.13),(.154,.012,0)]:
        tier=[]
        for i in original:
            row,col=divmod(i,nx+1)
            x,y=X[row,col],Y[row,col];d=dist[row,col]
            cut=ramp((.045-d)/.04)
            r=1-(inset+.03*cut+U(-.007,.007))/1.432
            u=max(-1.52,min(1.52,x))
            tier.append(len(v));v.append((u+(x-u)*r,y*r,z+retention*(Z[row,col]-.405)))
        for i,a in enumerate(edge):
            f.append((a,edge[i-1],tier[i-1],tier[i]))
        edge=tier
    f.append(tuple(reversed(edge)))
    return v,f
clod,cp=newmat('01  /  alluvium, wet umber',(.30,.156,.062),.83)
# Linear textures in bed coordinates. The same fractured material becomes
# less scattering and more specular where the wetting front has arrived.
def makegrain():
    y,x=np.mgrid[-1.6:1.6:660j,-3.2:3.2:1320j]
    d,layer=cracks(x,y)
    lo=noise(x,y,3.3,33);mid=noise(x,y,14.1,38)
    grit=noise(x,y,74,385);micro=noise(x,y,157,98)
    value=(.64+1.88*layer+.102*lo+.144*mid+.227*grit+.204*micro)
    value*=1-.75*ramp((.038-d)/.034)
    value*=1-.44*ramp((-grit-.49)/.37)
    value+=.22*ramp((micro-.46)/.33)
    return np.stack((np.clip(value,.02,1.3),ramp((.067-d)/.066),.42+.31*grit+.17*micro+.11*mid),axis=2)
grain=packed('Dry loam | minerals, fissure, height',makegrain())
wet,xyz=local(clod,.0)
split=shader(clod,'SeparateColor',-1420,105)
link(clod,uv(clod,xyz,grain,-1910,171),split.inputs[0])
# Increase absorption at crack walls and the hollows between grains first.
w=mathnode(clod,'MULTIPLY',wet,mathnode(clod,'ADD',1,mathnode(clod,'MULTIPLY',split.outputs[1],.78,-830,401),-644,482),-443,569)
w=mathnode(clod,'MINIMUM',1,w,-243,647)
dry=blend(clod,1,split.outputs[0],rgb(.604,.41,.252),-933,57,'MULTIPLY')
dark=blend(clod,1,split.outputs[0],rgb(.084,.044,.024),-921,-140,'MULTIPLY')
link(clod,blend(clod,w,dry,dark,-340,275),cp.inputs[0])
r=mathnode(clod,'ADD',.37,mathnode(clod,'MULTIPLY',.214,split.outputs[1],-744,826),-562,842)
link(clod,mathnode(clod,'SUBTRACT',.854,mathnode(clod,'MULTIPLY',w,r,-321,885),-122,863),cp.inputs['Roughness'])
bump=shader(clod,'Bump',-302,-351)
bump.inputs['Strength'].default_value=.38;bump.inputs['Distance'].default_value=.0094
link(clod,split.outputs[2],bump.inputs['Height']);link(clod,bump.outputs['Normal'],cp.inputs['Normal'])
link(clod,mathnode(clod,'MULTIPLY',w,.11,-450,-592),cp.inputs['Coat Weight'])
cp.inputs['Coat Roughness'].default_value=.221
v,f=soil_geometry()
terra=mesh('Warped clay plates   /   continuous outer cut',v,f,clod,bed)
del v,f
# Faceted particles embedded at their true elevations, some pale mineral
# chips, others the same colour as their parent material.
loose=Batch();chips=Batch()
quartz,qp=newmat('Feldspar fleck',(.384,.261,.168),.62)
for j in range(7150):
    x=U(-2.954,2.954);y=U(-1.427,1.427)
    if hypot(max(0,abs(x)-1.52),y)>1.392:continue
    z=ground(x,y)
    if z<.324:continue
    size=.005+.032*rand()**5.5
    a=U(0,2*pi);points=[]
    for k in range(5):
        u=a+2*pi*k/5;rad=size*U(.69,1.32)
        points.append((x+rad*cos(u),y+rad*sin(u),z+size*U(-.42,.13)))
    points.append((x+.24*size,y-.24*size,z+size*U(.36,.92)))
    points.append((x-.2*size,y,z-size))
    target=chips if rand()<.109 else loose
    target.add(points,[(k,(k+1)%5,5) for k in range(5)]+[((k+1)%5,k,6) for k in range(5)])
loose.make('Loose fines',clod,bed);chips.make('Mineral flecks',quartz,bed)
# A few fine roots and dry straw, small enough to maintain scale.
flax,p0=newmat('Dry fibre',(.227,.133,.048),.84)
for j in range(64):
    x=U(-2.6,2.6);y=U(-1.3,1.3);a=U(0,2*pi);l=U(.051,.241)
    if hypot(max(0,abs(x)-1.52),y)>1.22 or ground(x,y)<.394:continue
    pts=[]
    for q in range(6):
        u=q/5;xx=x+l*u*cos(a);yy=y+l*u*sin(a)+.017*sin(u*3.4)
        pts.append((xx,yy,max(.38,ground(xx,yy))+.006+.007*sin(u*pi)))
    shoot('Straw',pts,U(.002,.0063),flax,None)
# Each seedling rises through a pre-existing crack. Eased stem extension
# exposes a hook, then paired cotyledons open on separate hinges.
stem2,stemShader=newmat('Hypocotyl',(.204,.351,.036),.51)
cot,p1=newmat('Emerald cotyledon',(.135,.325,.014),.36,.078)
attr=shader(cot,'VertexColor',-714,386);attr.layer_name='Sap'
veins=shader(cot,'TexNoise',-927,-150);veins.inputs['Scale'].default_value=16;veins.inputs['Detail'].default_value=4
tone=blend(cot,.27,attr.outputs[0],veins.outputs[0],-435,244,'MULTIPLY')
link(cot,tone,p1.inputs[0])
p1.inputs['Subsurface Weight'].default_value=.077;p1.inputs['Subsurface Scale'].default_value=.019
p1.inputs['Specular IOR Level'].default_value=.29
p2=shader(cot,'Bump',-451,-124);p2.inputs['Distance'].default_value=.0018;p2.inputs['Strength'].default_value=.3
link(cot,veins.outputs[0],p2.inputs['Height']);link(cot,p2.outputs[0],p1.inputs['Normal'])
midrib,rp=newmat('Central vein',(.32,.491,.057),.45)
hull,hp=newmat('Split testa',(.086,.037,.015),.73)
def cotyledon(sign,length,width,colour,angle):
    vs=[];fs=[];colors=[];line=[]
    for j in range(24):
        u=j/23
        w=(.006+sin(u*pi)**.64*(.49+.8*u))*width
        z=length*(.326*sin(u*pi*.88)+.016*u)
        for k in range(11):
            v=(k-5)*.2;ridge=abs(v)**1.4*.14*w
            p=V((u*length,w*v+.024*sin(3*u),z+ridge+.024*v*u+.004*cos(v*10)*u))
            vs.append(p)
            keylight=.76+.39*u+.06*abs(v)+.079*math.sin(22*u-4*abs(v))
            colors.append(tint(colour,keylight))
            if k==5:line.append((p.x,p.y,p.z+.001))
            if j*k:
                a=len(vs)-1;fs.append((a-12,a-1,a,a-11))
    ob=mesh('Cotyledon',vs,fs,cot,garden,colors)
    shoot('Midrib',line[:-3:2],.00196,midrib,ob)
    for j in (5,9,13):
        for k in (-1,1):
            shoot('Vein',[vs[(j+a)*11+5+k*a]+V((0,0,.0008)) for a in range(5)],.00083,midrib,ob)
    return ob
def germinate(idx,x0,y0,size,az,lag):
    # Choose a nearby crack, using the actual warped fracture grid.
    penalty=(X-x0)**2+(Y-y0)**2+np.minimum(dist,.04)*3.31+np.maximum(0,Z-.328)*2
    iy,ix=np.unravel_index(np.argmin(penalty),penalty.shape)
    x=float(X[iy,ix]);y=float(Y[iy,ix]);z=ground(x,y)-.012
    entry,peak,q=uptake(x,y)
    clear=next((i/60 for i in range(141) if motion(i/60)[2]-x>1.11),2.0)
    start=max(clear+.07,entry+.62)+lag
    print('seed',idx,'root',round(x,3),round(y,3),'wet',round(entry,3),round(q,2),'start',round(start,3),flush=True)
    assert q>.32 and start<3.56
    parent=put(bpy.data.objects.new('Seedling %02d'%idx,None),garden)
    parent.location=(x,y,z)
    parent['first_moisture']=entry;parent['emergence']=start
    par=put(bpy.data.objects.new('Leaf node',None),garden);par.parent=parent
    colour=choice([(.101,.338,.014),(.184,.389,.023),(.055,.274,.012),(.116,.4,.024)])
    # Stem rings on a growing curved axis. The head stays attached to the tip.
    def axis(t,u):
        gain=span(t,start,start+1.53)
        bend=span(t,start+.52,start+1.93)
        curl=1-bend
        height=(.067+(.247+.57*size)*gain)
        sag=.43*height*curl*span(u,.68,1)
        a=.156*size*sin(2.86*u)*curl+size*u*u*(.096+.044*sin(t*3+idx))*bend
        return V((a*cos(az),a*sin(az),height*u-sag))
    def shape(t):
        v=[]
        for j in range(19):
            u=j/18;center=axis(t,u)
            tangent=(axis(t,u+.002)-axis(t,u-.002)).normalized()
            a=tangent.cross(V((-sin(az),cos(az),0))).normalized()
            b=tangent.cross(a)
            for k in range(10):
                ang=k*2*pi/10
                v.append(center+(a*cos(ang)+b*sin(ang))*(.010+.011*size)*(1-.29*u))
        return v
    fs=[(10*j+k,10*j+(k+1)%10,10*j+10+(k+1)%10,10*j+10+k) for j in range(18) for k in range(10)]
    tube=mesh('Uncurling stem',shape(0),fs,stem2,garden);tube.parent=parent
    tube.shape_key_add(name='Embryo')
    samples=[start+i*.18 for i in range(1,12)]+[start+2.31,5.0]
    samples=sorted(set(round(t*60) for t in samples if t<=5))
    for j,tick in enumerate(samples):
        sk=tube.shape_key_add(name='Hook %02d'%j,from_mix=False)
        sk.data.foreach_set('co',np.asarray(shape(tick/60),np.float32).ravel())
        key(sk,'value',(samples[j-1] if j else int(start*60))+1,0)
        key(sk,'value',tick+1,1)
        if j+1<len(samples):key(sk,'value',samples[j+1]+1,0)
    for fc in tube.data.shape_keys.animation_data.action.layers[0].strips[0].channelbags[0].fcurves:
        for p in fc.keyframe_points:p.interpolation='LINEAR'
    siblings=[]
    for i in range(2):
        l=U(.363,.457)*size;w=l*U(.29,.438)
        blade1=cotyledon(i,l,w,tint(colour,U(.763,1.11)),az)
        blade1.parent=par
        siblings.append((blade1,az+i*pi+U(-.34,.34),U(-.44,.372)))
    for tick in range(0,N+1,2):
        t=tick/60;unfold=span(t,start+.24,start+1.91)
        key(par,'location',tick+1,axis(t,1))
        for i,(obj,angle,rot) in enumerate(siblings):
            f=span(t,start+.414+.16*i,start+1.678+.16*i)
            form=span(t,start+.15,start+1.59)
            key(obj,'scale',tick+1,(.016+.984*form,.012+.988*unfold,.014+.986*form))
            key(obj,'rotation_euler',tick+1,(rot+.05*sin(2.91*t+idx+i),-1.4+1.29*f+.032*sin(3.14*t+idx),angle))
    # The empty husk stays on the earth.
    for side in (-1,1):
        sx=x+.047*side;sy=y+.03*side
        o=sphere('Seed coat',(sx,sy,ground(sx,sy)+.006),(.026,.058,.021),hull,garden)
        o.rotation_euler=(.28,side*.55,az+side*.3)
for idx,data in enumerate([(-2.18,.23,1.14,-.46,.145),(-1.29,-.61,.664,.83,.418),
                           (-.84,.46,.92,.24,.31),(-.02,-.41,.689,-.96,1.011),
                           (-1.90,-.971,.482,.194,1.421)]):
    germinate(idx+1,*data)
