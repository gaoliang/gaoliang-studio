// Close-mic impression. Envelope onsets share the exact same timeline as build.py.
const fs=require('node:fs'), schedule=require('./timing.json');
const rate=48000, total=rate*schedule.n/60, tau=2*Math.PI;
const L=new Float64Array(total),R=new Float64Array(total);
let seed=182;
const rand=()=>((seed=(Math.imul(seed,1664525)+1013904223)>>>0)/4294967296);
function sound(time,len,pan,f){
  const start=Math.round(rate*time), l=Math.sqrt((1-pan)*.5),r=Math.sqrt((1+pan)*.5);
  for(let i=0;i<len*rate && i+start<total;i++){
    const x=f(i/rate,i),j=i+start;
    if(j<0)continue;
    L[j]+=x*l; R[j]+=x*r;
  }
}
function mode(t,pan,hz,level,decay,fall=0,attack=.00046){
  sound(t,decay*9,pan,u=>{
    const tdev=fall*.008*(1-Math.exp(-u/.008));
    return level*(1-Math.exp(-u/attack))*Math.exp(-u/decay)*Math.sin((u+tdev)*hz*tau);
  });
}
function cloth(t,pan,amplitude,seconds,lo,hi,drag=0){
  // Moving bandpass and aperiodic friction envelope over a plain weave.
  let p=0,q=0,w=0;
  const a=1-Math.exp(-tau*lo/rate),b=1-Math.exp(-tau*hi/rate);
  sound(t,seconds,pan,u=>{
    let v=2*rand()-1,x=u/seconds;
    p+=a*(v-p);q+=b*(v-q);
    w+=.008*(v-w);
    let env=Math.pow(Math.sin(x*Math.PI),1.4)*(1-.27*x);
    let rasp=1+drag*(.21*Math.sin(tau*(92*u+6*x*x))+.18*Math.sin(331*u)+w*2.6);
    return amplitude*(q-p)*env*rasp;
  })
}
function touch(t,pan,amp,tension){
  const f=tension*(.94+.12*rand()),a=amp*(.89+.15*rand());
  // A soft contact transient, textile backing and very short flex of the needle.
  cloth(t-.014,pan,.29*a,.029,370,4300);
  cloth(t-.005,pan,.115*a,.012,4700,10800);
  mode(t-.003,pan,172*f,.23*a,.012,.72);
  mode(t,pan,356*f,.163*a,.009,.24);
  mode(t+.0002,pan,771*f,.082*a,.006,-.034);
  mode(t+.0004,pan,2696*f,.022*a,.016);
  mode(t,pan,3719*f,.009*a,.023);
  cloth(t+.0023,pan,.056*a,.042,275,1400,.6);
}
let last;
for(let i=0;i<schedule.dur.length;i++){
  const f=(schedule.starts[i]-1)/60, t=schedule.dur[i]/60;
  const pan=-.51+i/24*1.02;
  if(!schedule.held.includes(i)){
    touch(f,pan,.55,.97);
    cloth(f+.002,pan,.085,.051,550,3800,.65);
    continue
  }
  // Contact the underside, draw the steel and floss up, turn, pierce, finally cinch.
  const a=f+.055*t,b=f+.58*t,c=f+.938*t;
  touch(a,pan,.66,1.03);
  cloth(a+.007,pan,.125,.155*t,820,6100,.84);
  mode(f+t*.19,pan,3089,.02,.034);
  cloth(f+t*.185,pan,.16,.21*t,650,3300,.81);
  cloth(f+t*.31,pan,.054,.235*t,290,1700,.22);
  touch(b,pan,.89,.914);
  cloth(b+.005,pan,.123,.155*t,890,3900,.82);
  mode(b+.009,pan,1347*(.99+.02*rand()),.032,.009,.12);
  cloth(f+t*.716,pan,.191,t*.207,930,6550,.77);
  cloth(f+t*.803,pan,.135,t*.136,120,1810,.67);
  touch(c,pan,.77,.745);
  last=c;
}
for(const [i,hz] of [1174.659,1760].entries()){
  const at=last+.012+.047*i;
  mode(at,.06,hz,.095,.058,0,.0038);
  mode(at,.16,hz*2.004,.022,.049,0,.0029);
  mode(at,.04,hz*.5,.048,.052,0,.0038);
}
const A=L.slice(),B=R.slice();
for(const [delay,level] of [[.0057,.125],[.0093,.090],[.0171,.048],[.025,.029],[.038,.020],[.058,.014],[.098,.007]]){
  const j=Math.round(delay*rate);
  for(let i=j;i<total;i++){
    L[i]+=B[i-j]*level;R[i]+=A[i-j]*level;
  }
}
let peak=0,sum=0;
for(let i=0;i<total;i++){
  const fade=Math.min(1,(total-i)/1800);
  L[i]=Math.tanh(L[i]*2.7)*fade;R[i]=Math.tanh(R[i]*2.7)*fade;
  peak=Math.max(peak,Math.abs(L[i]),Math.abs(R[i]));
  sum+=L[i]*L[i]+R[i]*R[i];
}
const raw=Buffer.alloc(44+total*4);
raw.write('RIFF');raw.writeUInt32LE(raw.length-8,4);raw.write('WAVEfmt ',8);raw.writeUInt32LE(16,16);
raw.writeUInt16LE(1,20);raw.writeUInt16LE(2,22);raw.writeUInt32LE(rate,24);raw.writeUInt32LE(rate*4,28);
raw.writeUInt16LE(4,32);raw.writeUInt16LE(16,34);raw.write('data',36);raw.writeUInt32LE(total*4,40);
for(let i=0;i<total;i++){
  raw.writeInt16LE(26500*L[i]/peak,44+i*4);raw.writeInt16LE(26500*R[i]/peak,46+i*4);
}
fs.writeFileSync(__dirname+'/needle.wav',raw);
console.log('48 kHz, stereo, '+total/rate+' s, RMS '+(20*Math.log10(Math.sqrt(sum/total/2)*26500/32768/peak)).toFixed(2)+' dBFS')
