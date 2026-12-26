// Synthetic Foley, in 60 fps timeline units. Short reflections wrap over the cut.
const fs=require('node:fs'),rate=48000,N=rate*6,TAU=Math.PI*2
let seed=461234
function rnd(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296}
const L=new Float64Array(N),R=new Float64Array(N)
const smooth=x=>x<=0?0:x>=1?1:x*x*(3-2*x)
function clip(frame,seconds,pan,gen){
  const start=Math.round(frame*800)
  for(let i=0;i<rate*seconds;i++){
    let t=i/rate,x=gen(t,t/seconds),j=(start+i+N)%N,p=typeof pan==='function'?pan(t/seconds):pan
    L[j]+=x*Math.sqrt((1-p)*.5); R[j]+=x*Math.sqrt((1+p)*.5)
  }
}
function ring(frame,hz,amp,d,p,sweep=0,attack=.0006){
  clip(frame,d*9,p,t=>amp*Math.exp(-t/d)*(1-Math.exp(-t/attack))*Math.sin(TAU*hz*(t+.011*sweep*(1-Math.exp(-t/.011)))))
}
function scrape(frame,d,p,amp,lo,hi,shape){
  let a=0,b=0
  const m=1-Math.exp(-TAU*lo/rate),n=1-Math.exp(-TAU*hi/rate)
  clip(frame,d,p,(t,u)=>{
    const x=2*rnd()-1
    a+=m*(x-a);b+=n*(x-b)
    return amp*(b-a)*(shape?shape(u):Math.sin(u*Math.PI)**1.7)
  })
}
function finger(f,p,k){
  ring(f,672*k,.085,.013,p,.22)
  ring(f,1461*k,.057,.009,p,.026)
  ring(f,238*k,.13,.015,p,1.94)
  scrape(f-.23,.011,p,.098,2800,9500)
}
function move(f,d,dir,weight){
  const pan=u=>f<147?-.48:dir*((dir>0?.58*u*u+.42*smooth(u):u**2.09)-.50)*.95
  // Friction accelerates with the stone, interrupted by coarse mineral contacts.
  let phase=0,grains=0,f1=0,f2=0,f3=0
  clip(f,d,pan,(t,u)=>{
    let velocity=Math.sin(u*Math.PI*.635)*smooth(u*12)*smooth((1-u)*39),v=2*rnd()-1
    phase+=TAU*(43+48*velocity)/rate
    f1+=.014*(v-f1);f2+=.044*(v-f2);f3+=.178*(v-f3)
    grains+=.0019*(v-grains)
    return weight*velocity*(1+.13*Math.sin(89*t)+grains*4.8)*(.70*f1+.34*(f2-f1)+.13*(f3-f2)+.011*Math.sin(phase))
  })
  // A rough plinth dragging on a flat mineral surface. The rasp is modulated
  // by the same stick-release rhythm as the sideways motion.
  let old=0,slow=0,res=0,prev=0
  clip(f,d,pan,(t,u)=>{
    const force=smooth(u*7.5)*smooth((1-u)*38)*(.24+.76*u)
    const x=2*rnd()-1
    old+=.235*(x-old);slow+=.041*(x-slow)
    const roughness=.65+.25*Math.sin(.716*(f+t*60)+.3*Math.sin((f+t*60)*.33))+.1*Math.sin(127*t)
    const hz=347+151*u+14*Math.sin(134*t)
    const next=2*.991*Math.cos(TAU*hz/rate)*res-.991**2*prev+.003*(old-slow)
    prev=res;res=next
    return weight*force*roughness*(.243*(old-slow)+.18*res+.022*(x-old))
  })
  let i=.04
  while(i<.986){
    let k=.7+.6*rnd(),a=weight*(.11+.89*i)*(.16+.84*rnd())
    ring(f+60*i*d,122*k,.079*a,.025,pan(i),.54)
    ring(f+60*i*d,281*k,.035*a,.014,pan(i),.133)
    scrape(f+60*i*d,.012,pan(i),.037*a,610,6000)
    i+=(.009+.033*rnd())/(d*(.52+i))
  }
}
function seat(f,p,amp){
  // Short crack, stone thump, and decaying resonances of the tray.
  scrape(f-.41,.022,p,.43*amp,430,8200)
  scrape(f-.34,.076,p,.57*amp,47,1800,u=>smooth(33*u)*Math.exp(-u*4))
  ring(f,51,.438*amp,.088,p,.96)
  ring(f,76,.26*amp,.074,p,.76)
  ring(f,128,.35*amp,.048,p,.93)
  ring(f,221,.20*amp,.034,p,.31)
  ring(f,357,.089*amp,.022,p,.042)
  ring(f+.22,1186,.040*amp,.021,p)
  for(let j=0;j<42;j++){
    let at=f+1.15+18*rnd()**1.6, pitch=351+2500*rnd()**1.7, v=.058*(1-(at-f)/22)*amp
    ring(at,pitch,v,.004+.014*rnd(),p+(rnd()-.5)*.43,.08)
    scrape(at-.13,.009,p,v,400,5700)
  }
}
// The soft contact taps match the screen overlay to the frame.
finger(13,-.41,.91)
move(31,.335,1,.43)
scrape(43,.31,-.26,.079,190,3200)
ring(54,318,.066,.042,-.24,1.38)
seat(66,-.48,.26)
finger(89,-.46,.92)
finger(99,-.46,1.052)
finger(108,-.44,1.165)
move(121,.47,1,.31)
move(147,80/60,1,1.014)

seat(227,.48,1)
ring(232,686,.075,.108,.29,-.04,.005);ring(235.8,1029,.065,.094,.29,.02,.004)
ring(272,503,.048,.048,.27,-.39)
move(279,57/60,-1,.931)
ring(300,508,.058,.065,.26,.77,.002)
seat(336,-.47,1.04);ring(345,127,.116,.039,-.37,.45)
const A=L.slice(),B=R.slice()
for(const [t,v] of [[.008,.125],[.018,.083],[.032,.062],[.053,.041],[.091,.027],[.143,.016]]){
  let d=Math.round(t*rate)
  for(let i=0;i<N;i++){L[i]+=B[(i+N-d)%N]*v;R[i]+=A[(i+N-d+53)%N]*v}
}
let peak=0,rms=0
for(let i=0;i<N;i++){
  L[i]=Math.tanh(3.45*L[i]);R[i]=Math.tanh(3.45*R[i])
  rms+=L[i]**2+R[i]**2;peak=Math.max(peak,Math.abs(L[i]),Math.abs(R[i]))
}
const b=Buffer.alloc(44+N*4)
b.write('RIFF');b.writeUInt32LE(b.length-8,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16)
b.writeUInt16LE(1,20);b.writeUInt16LE(2,22);b.writeUInt32LE(rate,24);b.writeUInt32LE(rate*4,28)
b.writeUInt16LE(4,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(N*4,40)
const gain=26400/peak
for(let i=0;i<N;i++){b.writeInt16LE(gain*L[i],44+4*i);b.writeInt16LE(gain*R[i],46+4*i)}
console.log('RMS dBFS',20*Math.log10(Math.sqrt(rms/2/N)*gain/32768))
fs.writeFileSync(__dirname+'/heavy.wav',b)
