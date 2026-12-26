#include <metal_stdlib>
using namespace metal;
struct Params {float4 card,key,photo,screen,brush;};
vertex float4 paneVertex(uint id [[vertex_id]]) {
    return float4(id==1 ? 3.0:-1.0,id==2 ? 3.0:-1.0,0,1);
}
constexpr sampler lin(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
float ramp(float a,float b,float x){return smoothstep(a,b,x);}
float hash(float2 x) {
    float3 v=fract(x.xyx*float3(.1031,.11369,.13787));
    v+=dot(v,v.yzx+19.19);
    return fract((v.x+v.y)*v.z);
}
float noise(float2 x){
    float2 p=floor(x),f=fract(x);
    f=f*f*(3.-2.*f);
    return mix(mix(hash(p),hash(p+float2(1,0)),f.x),mix(hash(p+float2(0,1)),hash(p+1),f.x),f.y);
}
float sd(float2 p,float2 size,float r) {
    float2 q=abs(p)-size+r;
    return length(max(q,0.))+min(max(q.x,q.y),0.)-r;
}
float4 over(float4 b,float3 c,float a) {
    a=saturate(a);
    return float4(c*a+b.rgb*(1-a),a+b.a*(1-a));
}
float snow(float2 p,float phase,float cols,float rad,float speed){
    p.x+=.018*sin(phase*6.283+cols);
    float2 cell=p*cols;
    float x=floor(cell.x),r=hash(float2(x,cols));
    speed+=floor(r*9.);
    cell.y+=r*10.-phase*speed;
    float2 idx=floor(cell);
    idx.y-=floor(idx.y/speed)*speed;
    float k=hash(idx+cols),v=hash(idx+1.3);
    float2 center=float2(.18+.64*k+.12*sin(phase*12.566+v*16.),.2+.6*v);
    float d=length((fract(cell)-center)*float2(1,.86));
    return (1.-ramp(rad*(.18+.25*k),rad*(.6+.8*v),d))*(.24+.73*k)*ramp(.24,.61,hash(idx+15.));
}
// Individual convex beads. A bright inverted reflection and fine dark meniscus
// remain legible even against the very dark roofs behind the pane.
float4 glassDrop(float4 b,float2 q,float amount,float3 env){
    float m=dot(q,q);
    float edge=1.-ramp(.8,1.,m);
    float3 c=mix(b.rgb+env*(1.-b.a),env.bgr*.53,.59);
    c*=1.-.73*ramp(.42,.9,m);
    float2 light=q+float2(.26,.49);
    c+=float3(.97,.99,1.)*(.77*exp(-52.*dot(light,light))+.66*exp(-45.*powr(abs(q.y-.60),2.))*max(0.,1.-2.6*q.x*q.x));
    c+=.12*ramp(.88,.96,m);
    return over(b,c,edge*amount);
}
float4 beads(float4 b,float2 p,float density,float size,float amount,float3 env){
    float2 v=p*density;
    float2 idx=floor(v);
    float a=hash(idx),k=hash(idx+7.3);
    float2 center=.27+.46*float2(hash(idx+3.7),k);
    float2 d=(fract(v)-center)/((.25+.75*a*a)*size);
    d.y*=.87+.2*k;
    if(dot(d,d)<1.)return glassDrop(b,d,amount*(.55+.45*k),env);
    return b;
}
// Soft, slanted drizzle beyond the window. Every column traverses an
// integer number of cells so its phase and illumination match at the cut.
float drizzle(float2 p,float phase,float columns) {
    float2 cell=float2(p.x+.125*p.y,p.y)*float2(columns,9.);
    float h=hash(float2(floor(cell.x),columns));
    float count=81.+floor(55.*h);
    cell.y+=h*7.-phase*count;
    float2 id=floor(cell);
    id.y-=floor(id.y/count)*count;
    float k=hash(id+21.64);
    float2 d=fract(cell)-float2(.14+.72*hash(id+9.3),.46);
    float dx=d.x/(.046+.042*h), dy=d.y/(.14+.25*k);
    return (1.-ramp(.36,1.,dx*dx+dy*dy))*ramp(.44,.96,k);
}
float4 runoff(float4 b,float2 p,float t,float origin,float strength,float3 env) {
    float lane=floor(p.x*13.);
    float rnd=hash(float2(lane,42.67)),k=hash(float2(lane,27.3));
    float start=origin+2.95*rnd;
    float dt=t-start;
    float u=ramp(-1.95,-.1,dt);
    float fall=max(0.,dt);
    float neck=ramp(-.32,0.,dt);
    float dx=fract(p.x*13.)-(.26+.48*k);
    float r=(.004+.006*k)*(.22+.78*u);
    float y=.001+r*(.7+1.2*neck)+fall*(.052+.88*fall);
    float len=1.+neck*.97*exp(-fall*31.)+fall*4.6;
    float2 q=float2(dx/13.-.008*fall,(p.y-y)/len)/r;
    if(dot(q,q)<1.) b=glassDrop(b,q,strength*(1.-ramp(.17,.53,fall))*(.38+.62*u)/(1.+3.*fall),env);
    return b;
}
float heatIcon(float2 p) {
    float d=abs(sd((p-float2(0,.045)),float2(.249,.163),.028))-.016;
    float x=clamp(round(p.x/.126),-1.,1.)*.126;
    float wire=abs(p.x-x-.015*sin(p.y*24.+.7))-.015;
    d=min(d,max(wire,abs(p.y+.054)-.17));
    float arrow=abs(abs(p.x-x)*1.4-(p.y+.239))-.020;
    d=min(d,max(arrow,abs(p.y+.208)-.042));
    return 1.-ramp(-.004,.007,d);
}
fragment float4 season(float4 pos [[position]],constant Params& u [[buffer(0)]],
                       texture2d<float> photo [[texture(0)]],texture2d<float> frost [[texture(1)]],
                       texture2d<float> ink [[texture(2)]],texture2d<float> labels [[texture(3)]],
                       texture2d<float> arrow [[texture(4)]],texture2d<float> plate [[texture(5)]]) {
    float2 pix=pos.xy, screen=pix/u.screen.xy;
    float t=u.screen.z;
    bool fog=u.screen.w>.5;
    float width=u.card.z, aspect=u.card.w/width;
    float2 uv=(pix-u.card.xy)/u.card.zw;
    float2 p=uv*float2(1,aspect);
    float2 scene=(pix-u.photo.xy)/u.photo.zw;
    float dist=-sd(p-float2(.5,aspect*.5),float2(.5,aspect*.5),.096);
    float4 b=u.brush.w>.5 ? plate.sample(lin,screen):float4(0.);
    float phase=fract(t/11.2);
    float hot=ramp(.53,1.02,t)*(1.-ramp(4.47,5.8,t));
    float thaw=ramp(.74,5.30,t)*(1.-ramp(6.32,10.88,t));
    float rain=0.;
    if(fog) {
        float2 q=pix/width;
        rain=drizzle(q,phase,62.)*.114+drizzle(q+.31,phase,41.)*.095;
        b=over(b,float3(1.,.92,.82),rain*(1.-ramp(-.002,.003,dist)));
    }
    if(!fog) {
        float2 world=pix/width;
        float flakes=snow(world,phase,26.,.093,34.)*.71+snow(world,phase,18.,.092,24.)*.47;
        b=over(b,float3(.87,.93,1.),flakes*(1.-ramp(-.001,.003,dist)*.82));
        float2 key=(pix-u.key.xy)/u.key.zw-.5;
        if(length(key)<.5){
            float a=hot*.68+thaw*.32;
            float pulse=ramp(.33,.5,t)*(1.-ramp(.5,.68,t));
            b=over(b,float3(.96,.36,.038),a*(.37+.4*ramp(.32,.51,length(key))));
            b=over(b,float3(1.),pulse*.26);
            b=over(b,mix(float3(1.),float3(1.,.85,.53),a),heatIcon(key*(1.+.12*pulse)));
        }
    }
    if(dist>0.) {
        float border=ramp(.0001,.003,dist);
        float grain=hash(floor(p*1420.));
        float mottled=noise(p*21.)*.48+noise(p*52.)*.29+noise(p*143.)*.23;
        float3 env=photo.sample(lin,scene,level(3.0)).rgb;
        float3 sharp=photo.sample(lin,scene,level(.45)).rgb;
        if(fog) {
            float2 touch=ink.sample(lin,uv).rg;
            float age=t-touch.y;
            float ageFade=1.-ramp(3.15,6.12,age+(mottled-.5)*1.35);
            float path=touch.x*ageFade;
            float swipe=ramp(.08,.94,path+.27*(mottled-.5)+.1*(grain-.5));
            float rim=exp(-45.*(path-.51)*(path-.51))*ageFade;
            float3 blur=photo.sample(lin,scene+(grain-.5)*.006,level(5.7)).rgb;
            float condensation=.39+.2*(mottled-.5)+.027*sin(6.283185*phase+noise(p*3.)*5.);
            float3 steam=mix(blur,float3(.74,.714,.687),condensation);
            steam+=(grain-.5)*.149+(noise(p*310.)-.5)*.085;
            float3 base=mix(steam,mix(sharp*.89,float3(1.,.92,.82),rain),swipe);
            base+=rim*(.12+.26*grain);
            b=over(b,base,border*(.84+.16*swipe));
            float wet=(1.-swipe)*ramp(.002,.018,dist);
            b=beads(b,p,144.,.25,.46*wet,env);
            b=beads(b,p,58.,.245,.65*wet,env);
            b=beads(b,p,27.,.17,wet*(.27+.65*mottled),env);
            b=beads(b,p,84.,.26,rim,env);
            // Water pushed to the lower edge of a stroke starts to run.
            float lane=floor(p.x*17.);
            float x=(lane+.16+.68*hash(float2(lane,13.)))/17.;
            float k=hash(float2(lane,6.));
            float2 seed=ink.sample(lin,float2(x,.29+.41*k)).rg;
            float dt=t-seed.y;
            float d=p.x-x-.0017*sin(p.y*42.+lane);
            float y0=(.29+.41*k)*aspect;
            float y=y0+max(0.,dt-.43)*(.036+.064*k);
            float water=ramp(.1,.7,dt)*(1.-ramp(3.,5.5,dt))*seed.x;
            if(p.y>y0 && p.y<y)b=over(b,sharp,.7*(1.-ramp(.0005,.0045,abs(d)))*water);
            b=glassDrop(b,float2(d,(p.y-y)*.65)/.006,water,env);
        } else {
            float r=frost.sample(lin,uv).r;
            float edge=1.-ramp(.008,.126,dist+.045*(mottled-.5));
            float wireY=(round((uv.y-.5)/.25)*.25+.5);
            wireY=clamp(wireY,.25,.75);
            float dy=abs(uv.y-wireY)*aspect;
            float delay=.51*(1.-uv.x)+.18*sin(uv.x*9.+wireY*21.);
            float ripple=noise(p*8.)-.5;
            float depth=dy+.033*(mottled-.5)+.006*(grain-.5)+.023*r+.022*edge+.026*ripple;
            float melt=1.-ramp(-.007,.006,depth+.009-(.218-.070*delay)*thaw);
            melt*=ramp(0.,.07,thaw);
            if(t>6.32) {
                // Crystals regrow inward from cold edges after the heater is off.
                float freeze=1.-thaw;
                float front=dist+.08*ripple+.036*(mottled-.5)-.026*r;
                melt=ramp(-.028,.018,front+.075-.36*freeze);
            }
            float snowpack=(1.-melt)*border;
            float crystal=saturate(r*(.30+edge*.91)+edge*.09);
            float sheen=.16*(1.-thaw);
            b=over(b,sharp*.76,border*(.27+.65*melt)*ramp(.003,.019,dist));
            b=over(b,float3(.52,.69,.86),snowpack*(.11+sheen*edge+.09*(mottled-.5)));
            float dY=frost.sample(lin,uv+float2(.00055,.0016)).r;
            float3 ice=float3(.73,.87,1.)+.25*(r-dY)+.18*grain;
            b=over(b,ice,crystal*snowpack);
            float wire=hot*ramp(.48,.94,t-.42*(1.-p.x))*ramp(.012,.058,dist);
            float glow=exp(-dy*64.);
            b=over(b,float3(1.,.37,.04),wire*.49*glow);
            b=over(b,float3(1.,.76,.34),wire*exp(-dy*535.));
            b=over(b,float3(1.,.95,.77),wire*(1.-ramp(.00038,.0013,dy)));
            float4 type=labels.sample(lin,uv,level(.28+snowpack*1.38));
            b=type*(1.-.37*crystal*snowpack)+b*(1.-type.a*(1.-.37*crystal*snowpack));
            float wet=border*melt*(1.-ramp(5.,8.,t))*(.62+edge*.38);
            b=beads(b,p,87.,.19,wet*.58,env);
            b=beads(b,p,35.,.16,wet*.71,env);
            float lane=floor(p.x*18.);
            float k=hash(float2(lane,45.));
            float a=t-1.83-2.*k;
            float startY=.066+hash(float2(lane,83.))*.224;
            float yy=startY+(.037+.052*hash(float2(lane,11.9)))*max(a,0.)*max(a,0.);
            float xx=(lane+.3+.4*hash(float2(3.,lane)))/18.+.002*cos(yy*35.);
            b=glassDrop(b,float2(p.x-xx,(p.y-yy)*.77)/(.003+.005*hash(float2(lane,22.))),wet*ramp(-.2,.25,a),env);
        }
    }
    if(p.x>.07 && p.x<.93 && p.y>aspect-.014) {
        float3 env=photo.sample(lin,scene,level(2.)).rgb;
        b=runoff(b,float2(p.x,p.y-aspect),t,fog ? 3.4:3.35,fog ? .85*ramp(0.,1.8,t):thaw,env);
    }
    if(!fog) {
        b=over(b,float3(.98,.99,1.),snow(pix/width,phase,9.,.076,21.)*.35);
    } else if(u.brush.z<.5){
        float2 q=(pix-u.card.xy-u.brush.xy*u.card.zw)/width;
        float2 wh=float2(.034,.052);
        float2 mouse=(q+.002)/wh;
        if(all(mouse>=0.) && all(mouse<1.)) {
            float4 a=arrow.sample(lin,mouse)*ramp(.1,.4,t)*(1.-ramp(4.45,4.98,t));
            b=a+b*(1.-a.a);
        }
    }
    return b;
}
