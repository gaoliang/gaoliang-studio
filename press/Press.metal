#include <metal_stdlib>
using namespace metal;
struct State {
    float4 motion; // paper advanced, roller time, impulse envelope, key travel
    float4 pull;   // lateral pull, downward pull, torn fraction, direction
    float4 fly;    // horizontal, vertical, angle, opacity
};
struct V {
    float4 position [[position]];
    float2 uv;
    float3 world;
    float2 local;
};
float randomAt(float2 p) {
    float3 a = fract(p.xyx * float3(.1031,.1030,.0973));
    a += dot(a, a.yzx + 33.33);
    return fract((a.x+a.y)*a.z);
}
float noise(float2 p) {
    float2 a=floor(p),b=fract(p);
    b=b*b*(3.-2.*b);
    return mix(mix(randomAt(a),randomAt(a+float2(1,0)),b.x),
               mix(randomAt(a+float2(0,1)),randomAt(a+1.),b.x),b.y);
}
float2 rotate(float2 v, float theta) {
    return float2(v.x*cos(theta)-v.y*sin(theta),v.x*sin(theta)+v.y*cos(theta));
}
float4 project(float2 p) {return float4(p.x/270.-1.,1.-p.y/330.,0,1);}
vertex V cover(uint i [[vertex_id]]) {
    float2 uv=float2(i&1,i>>1);
    return {project(uv*float2(540,660)),uv,float3(0),float2(0)};
}
float box(float2 q,float2 halfSize,float r) {
    float2 d=abs(q)-halfSize+r;
    return length(max(d,0.))+min(max(d.x,d.y),0.)-r;
}
fragment float4 housing(V in [[stage_in]], constant State &s [[buffer(0)]],
                       texture2d<float> body [[texture(0)]]) {
    constexpr sampler samp(filter::linear,address::clamp_to_zero);
    float2 p=in.uv*float2(540,660)-float2(90,4);
    if(p.y>158.)return 0;
    float d=box(p-float2(180,46),float2(176,38),15.);
    float sh=.24*exp(-max(0.,d)*.074)+.22*exp(-max(0.,d)*.24);
    float2 uv=p;
    if (box(p-float2(320,24),float2(15,11.2),5.5)<0.)uv.y-=s.motion.w*1.85;
    float4 c=body.sample(samp,uv/float2(360,80));
    float brushed=.035*(randomAt(floor(uv*2.3))-.5)+.012*(noise(uv*float2(.09,4))-.5);
    c.rgb+=brushed*c.a;
    float dist=length(p-float2(289.5,24.7));
    float light=.46+.52*mix(1.,.5+.5*cos(s.motion.y*38.),s.motion.z);
    c.rgb=mix(c.rgb,float3(.20,.97,.54)*light,1.-smoothstep(2.35,3.15,dist));
    c.rgb+=light*(float3(.02,.38,.12)*exp(-dist*dist*.038)+float3(.65)*exp(-4.*pow(length(p-float2(289,23.6)),2.)));
    c.a+=sh*(1.-c.a)*smoothstep(-4.,12.,p.y)*(1.-smoothstep(98.,158.,p.y));
    return c;
}
// Roll the sheet out of the slit. The material coordinate follows the paper,
// while distance from the rollers governs curvature and projected depth.
vertex V sheet(uint id [[vertex_id]], constant State &s [[buffer(0)]],
               constant int &pass [[buffer(1)]]) {
    constexpr int cols=52, rows=112;
    constexpr int2 corners[6]={int2(0,0),int2(1,0),int2(0,1),int2(0,1),int2(1,0),int2(1,1)};
    int cell=int(id/6);
    float2 uv=float2(int2(cell%cols,cell/cols)+corners[id%6])/float2(cols,rows);
    bool shadow=pass>0;
    if(shadow)uv=uv*1.46-.23;
    float2 f=clamp(uv,0.,1.);
    float x=f.x*2.-1., v=f.y, feed=s.motion.x, t=s.motion.y;
    float y=v*feed, paper=428.-feed+y;
    float u=y/428.,settle=s.motion.z;
    float side=.5+.5*x*s.pull.w;
    float torn=s.pull.z;
    float free=1.-smoothstep(torn-.11,torn+.04,side);
    free*=smoothstep(0.,.16,torn);
    free=mix(free,1.,smoothstep(.90,1.,torn));
    float tail=smoothstep(0.,92.,y);
    float wave=settle*tail*mix(.45,1.,v);
    float wind=sin(.029*y-t*13.+x*.75);
    float curl=exp(-.029*(428.-paper));
    float corner=exp(-.026*(428.-paper)-2.65*(1.-x));
    float g=tail*(5.+8.*u+1.7*cos(3.8*x+u*3.)+2.1*sin(y*.043+x*1.2)
                   +.63*cos(y*.109+x*2.6)+.35*sin(7.*x+y*.023));
    float z=g+(curl*8.+corner*21.)*tail+wave*(7.*wind+3.*cos(7.*u-t*9.));
    float loose=free*(1.-u)*(1.-u);
    float drag=s.pull.x,down=s.pull.y;
    float tension=min(1.,length(s.pull.xy)/65.);
    z+=tension*(tail*(7.*sin(5.*x+7.*u)+12.*sin(u*3.+x))+17.*loose);
    float2 p=float2(140.*x,y);
    p.x+=(1.9*sin(y*.021)+.85*u)*tail + wave*3.1*sin(y*.025-11.*t);
    p.x+=drag*(u*u*.83+.17*loose)+x*(z*.046);
    p.y+=.8*sin(x*2.3+u*6.)*tail-2.8*curl*tail-10.*corner*tail;
    p.y+=wave*(2.2*wind+1.2*x) + down*(.13*u+.71*loose)-x*drag*.27*(u+.14*loose);
    p.y-=u*u*drag*drag/840.;
    p=rotate(p-float2(0,150),s.fly.z)+float2(270,208)+s.fly.xy;
    if(shadow){
        p+=float2(.16*z,2.+z*.56)+(uv-f)*float2(280,feed);
    }
    return {project(p),uv,float3(p,z),float2(280.*uv.x,428.-feed+uv.y*feed)};
}
fragment float4 thermal(V in [[stage_in]], constant State &s [[buffer(0)]],
                        constant int &pass [[buffer(1)]], texture2d<float> bill [[texture(0)]]) {
    constexpr sampler samp(filter::linear,address::clamp_to_edge);
    float2 p=in.local;
    float3 normal=normalize(cross(dfdx(in.world),dfdy(in.world)));
    float z=max(0.,in.world.z),v=in.uv.y;
    float fromSlot=in.world.y-58.;
    float feed=s.motion.x;
    if(pass>0){
        float2 q=(in.uv-.5)*float2(280,feed);
        float b=box(q,float2(137,feed*.5-3.),min(16.,feed*.36));
        float blur=pass==1? 17.+z*.82 : 3.+z*.42;
        float a=1.-smoothstep(-blur,blur,b);
        float fade=smoothstep(0.,26.,fromSlot)*s.fly.w*(pass==1?.16:.17);
        return float4(.048,.042,.036,1.)*(a*fade);
    }
    float tooth=abs(fract(p.x/5.6)-.5)*5.25;
    float jitter=randomAt(floor(p.xx*3.))*.62;
    float bottom=427.6-tooth-jitter;
    float top=smoothstep(0.,1.,s.pull.z)*(1.7+tooth+2.*noise(p.xx*.18)+jitter);
    float alpha=smoothstep(-.18,.39,bottom-p.y)*smoothstep(0.,.55,p.y-top);
    float2 pixel=floor(p*3.);
    float grain=randomAt(pixel)-.5;
    float fibres=noise(p*float2(.72,2.6))-.5;
    float stripe=noise(float2(8.,p.y*3.))-.5;
    float mottling=noise(p*.085)+noise(p*.26)-1.;
    float2 printUV=(p+float2(grain*.26,stripe*.23))/float2(280,428);
    float3 col=bill.sample(samp,printUV).rgb;
    float density=1.-min(col.g,col.b);
    float dropout=smoothstep(.74,.93,grain+.48+fibres*.47);
    col=mix(col,float3(1.),density*(.043+.18*dropout+.09*stripe+.06*grain));
    // Warm diffuse stock, shallow creases, and a tight shadow under the cutter.
    float exposure=.956+.295*normal.x-.30*normal.y-.18*(1.-normal.z);
    exposure+=.033*grain+.021*fibres+.011*mottling+.008*stripe;
    exposure-=.025*pow(abs(in.uv.x*2.-1.),4.);
    exposure+=.016*sin(p.y*.038+in.uv.x*1.2);
    float gap=max(0.,fromSlot);
    float occlusion=(.52*exp(-gap*.20)+.21*exp(-gap*.064))*(1.-s.pull.z);
    col*=float3(1.,.997,.983)*(exposure-occlusion);
    col+=.09*(1.-smoothstep(0.,.86,bottom-p.y));
    col-=.11*(1.-smoothstep(0.,.7,min(p.x,280.-p.x)));
    alpha*=s.fly.w;
    return float4(col*alpha,alpha);
}
