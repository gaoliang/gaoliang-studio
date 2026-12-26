"""Depth-integrated capillary transport, in set units and shot time.
The bed holds mobile water and a bound fraction. Sealed sides, no evaporation.
All transfers are face-paired, and the drop supplies only what cells take up.
This is an art-directed time lapse, not a calibrated soil column."""
import json,math
import numpy as np

def ramp(x):
    q=np.clip(x,0.,1.)
    return q*q*(3-2*q)
def noise(x,y,s,seed):
    rng=np.random.default_rng(seed)
    t=rng.uniform(-1,1,(267,267)).astype('f')
    a=x*s+43;b=y*s+38
    i=np.floor(a).astype('i');j=np.floor(b).astype('i')
    u=ramp(a-i);v=ramp(b-j)
    def val(a,b):return t[(j+a)%267,(i+b)%267]
    return (1-v)*((1-u)*val(0,0)+u*val(0,1))+v*((1-u)*val(1,0)+u*val(1,1))
def mask(x,y):
    return np.hypot(np.maximum(0,abs(x)-1.52),y)
def cracks(x,y):
    # Warped cells with a range of scales and ragged shoulders.
    u=x+.161*noise(x,y,2.45,19)+.056*noise(x,y,7.5,24)+.009*noise(x,y,31,9)
    v=y+.132*noise(x,y,2.5,44)+.051*noise(x,y,8.4,6)+.012*noise(x,y,29,18)
    a=np.full_like(u,100.);b=a.copy();label=np.zeros_like(u)
    rng=np.random.default_rng(129)
    for j in range(-3,4):
        for i in range(-5,6):
            p=.655*(i+rng.uniform(-.49,.49));q=.618*(j+rng.uniform(-.499,.499));w=rng.uniform(-.065,.065)
            d=(u-p)**2+(v-q)**2
            b=np.minimum(b,np.maximum(a,d));label=np.where(d<a,w,label);a=np.minimum(a,d)
    major=.5*(np.sqrt(b)-np.sqrt(a))
    # A second, discontinuous network of much finer desiccation fissures.
    u=u*3.95;v=v*3.96
    ix=np.floor(u).astype('i');iy=np.floor(v).astype('i')
    a[:]=100;b[:]=100
    seeds=rng.uniform(.09,.91,(2,80,80))
    for j in range(-1,2):
        for i in range(-1,2):
            dx=ix+i;dy=iy+j
            d=(u-dx-seeds[0,dy,dx])**2+(v-dy-seeds[1,dy,dx])**2
            b=np.minimum(b,np.maximum(a,d));a=np.minimum(a,d)
    micro=.126*(np.sqrt(b)-np.sqrt(a))
    minor=.023+.68*micro+.055*ramp((noise(x,y,2.93,59)+.42)*1.7)
    return np.minimum(major,minor),label
def motion(t):
    u=max(0,min(1,(t-.31)/1.66))
    # Minimum-jerk slide with a bounded elastic response to the detent.
    v=30*u*u*(1-u)**2/1.875
    press=math.sin(math.pi*max(0,min(1,(t-.11)/.42)))**2
    dx=max(0,t-1.94)
    spring=math.sin(20*dx)*math.exp(-6.6*dx)*max(0,min(1,(1.24-dx)/.23))
    x=-1.47+2.94*u**3*(10-15*u+6*u*u)+.053*spring-.028*press
    return t,1,x,press,v,math.exp(-((t-1.94)/.13)**2),spring
def solve(clay,root):
    h=1/30
    xx=(np.arange(192)+.5)*h-3.2;yy=(np.arange(96)+.5)*h-1.6
    x,y=np.meshgrid(xx,yy)
    bed=mask(x,y)<=1.455
    d,_=cracks(x,y)
    fissure=ramp((.072-d)/.061) if clay else np.zeros_like(x)
    fib=noise(x,y,3,4)+.4*noise(x,y,8,29)
    # K is represented as a lattice conductance per integration substep.
    K=bed*np.minimum(.217,(.031 if clay else .122)*np.exp(.67*fib)+.18*fissure)
    cx=np.minimum(K[:,1:],K[:,:-1]);cy=np.minimum(K[1:],K[:-1])
    mobile=np.zeros_like(x);fixed=np.zeros_like(x)
    first=np.full_like(x,6.);last=first.copy()
    # Truncated unit sphere above z=-0.55, stretched into a sessile lens.
    volume=math.pi*(2/3+.55-.55**3/3)*1.126*1.096*.96
    budget=volume
    dose=.17 if clay else .147
    report=[];history=[]
    for frame in range(300):
        t=frame/60
        _,_,p,push,v,_,ring=motion(t)
        a=(budget/volume)**(1/3)
        rx=.934*a*(1+.112*push+.109*v+.021*ring)
        ry=.908*a*(1+.05*push-.035*v)
        brush=ramp((1.05-np.hypot((x-p)/rx,(y+.131)/ry))/.17)*bed
        for sub in range(18 if clay else 7):
            # At rest a partially saturated patch under the cap slows intake.
            rate=(.0053+.021*v+.012*push)*(.99+.89*fissure)*np.exp(.425*fib)
            if clay:rate*=.18+.44*fissure
            take=np.maximum(0,1-fixed-mobile)*brush*rate
            take*=min(1,max(0,(budget-.415*volume)/(take.sum()*h*h*dose+1e-15)))
            budget-=take.sum()*h*h*dose;mobile+=take
            fluxX=cx*(mobile[:,1:]-mobile[:,:-1])
            fluxY=cy*(mobile[1:]-mobile[:-1])
            mobile[:,1:]-=fluxX;mobile[:,:-1]+=fluxX
            mobile[1:]-=fluxY;mobile[:-1]+=fluxY
            bind=mobile*(.00121 if clay else .00275)*np.maximum(0,1-fixed)
            fixed+=bind;mobile-=bind
        moisture=fixed+mobile
        history.append(moisture.copy())
        first=np.where((moisture>.041)&(first>5),t,first)
        last=np.where((moisture>.272)&(last>5),t,last)
        absorbed=moisture.sum()*(h*h*dose)
        assert np.min(moisture)>-1e-9 and abs(budget+absorbed-volume)<1e-8
        report.append(dict(time=t,free=budget,bed=absorbed))
    peak=np.max(history,axis=0)
    # Gather local arrival times and intensities for stable Blender playback.
    # Photometric response has a toe at low moisture and plateaus near saturation.
    amplitude=ramp(peak/(.197 if clay else .255))
    last=np.where(last>5,first+.95,last)
    first=np.minimum(5,first)
    last=np.minimum(5.6,np.maximum(first+.23,last))
    for arr in (first,last,amplitude):
        # Extend one pixel across the physical boundary for the side faces.
        for _ in range(4):
            a=np.pad(arr,1,mode="edge")
            reduce=np.maximum if arr is amplitude else np.minimum
            arr[:]=np.where(bed,arr,reduce(reduce(a[:-2,1:-1],a[2:,1:-1]),reduce(a[1:-1,:-2],a[1:-1,2:])))
    total=dict(initial=volume,frames=report,coverage=float((amplitude[bed]>.65).mean()))
    (root/'water.json').write_text(json.dumps(total,indent=1))
    print('Wet fraction',total['coverage'],'free fraction',budget/volume,flush=True)
    def at(x0,y0):
        i=int(np.clip((x0+3.2)/h,0,191));j=int(np.clip((y0+1.6)/h,0,95))
        return tuple(float(arr[j,i]) for arr in (first,last,amplitude))
    return np.stack([first/6,last/6,amplitude],axis=-1),at,[r['free']/volume for r in report]
