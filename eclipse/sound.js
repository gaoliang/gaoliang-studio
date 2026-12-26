// Umbra. A quiet, continuous airy sweep with two short glass resonances.
const fs=require('node:fs'), rate=48000,n=rate*5,tau=2*Math.PI
const L=new Float64Array(n),R=new Float64Array(n)
let seed=73031
function noise(){seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/2147483648-1}
function write(i,x,p){i=(i+n)%n;L[i]+=x*Math.sqrt(.5-.5*p);R[i]+=x*Math.sqrt(.5+.5*p)}
function bell(at,f,amp,attack,release,pan,detune=0){
  for(let i=0;i<rate*Math.min(4.9,10*release);i++){
    const s=i/rate,u=s+detune*.065*(1-Math.exp(-s/.065))
    write(Math.round(at*rate)+i,amp*Math.sin(tau*f*u)*(1-Math.exp(-s/attack))*Math.exp(-s/release),pan)
  }
}
function wave(at,span,direction){
  let bass=0,air=0,sub=0
  for(let i=0;i<span*rate;i++){
    const q=i/(span*rate),v=noise(), envelope=Math.sin(Math.PI*q)**2
    sub+=.0035*(v-sub)
    bass+=(.024+.031*envelope)*(v-bass)
    air+=(.068+.155*(direction===1?1-q:q))*(v-air)
    write(Math.round(at*rate)+i,envelope*(.16*(bass-sub)+.021*(air-bass)),direction*(q-.5)*1.22)
  }
}
wave(.18,1.78,1);wave(3.024,1.76,-1)
for(let i=0;i<n;i++){
  const t=i/rate,b=.5-.5*Math.cos(tau*t/5)
  write(i,.041*b*b*Math.sin(tau*73.4*t)+.016*b*Math.sin(tau*146.8*t),.08)
}
for(const [t,f,p] of [[1.858,880,.34],[3.19,1320,.395]]){
  bell(t-.096,f,.042,.054,.194,p)
  bell(t-.04,2.004*f,.009,.029,.17,p-.16)
  bell(t,f*.5,.035,.005,.31,.01)
}
for(const [t,k,p] of [[.341,1,-.29],[1.942,.77,.32],[3.1,.94,.31],[4.644,1.04,-.32]]){
  bell(t,242*k,.15,.0009,.021,p,1.55)
  bell(t,630*k,.062,.0007,.012,p,.05)
  bell(t,1076*k,.039,.0009,.008,p)
  bell(t+.005,107*k,.115,.0013,.039,p,.54)
}
const l=L.slice(),r=R.slice()
for(const [t,a] of [[.017,.123],[.036,.087],[.072,.057],[.134,.034],[.204,.027]]){
  const d=Math.round(rate*t)
  for(let i=0;i<n;i++){L[i]+=r[(i+n-d)%n]*a;R[i]+=l[(i+n-d+23)%n]*a}
}
let peak=0,rms=0
for(let i=0;i<n;i++){peak=Math.max(peak,Math.abs(L[i]),Math.abs(R[i]));rms+=L[i]**2+R[i]**2}
const b=Buffer.alloc(44+4*n)
b.write('RIFF');b.writeUInt32LE(b.length-8,4);b.write('WAVEfmt ',8);b.writeUInt32LE(16,16)
b.writeUInt16LE(1,20);b.writeUInt16LE(2,22);b.writeUInt32LE(rate,24);b.writeUInt32LE(rate*4,28)
b.writeUInt16LE(4,32);b.writeUInt16LE(16,34);b.write('data',36);b.writeUInt32LE(n*4,40)
const gain=Math.min(23800/peak,2430/Math.sqrt(rms/(2*n)))
for(let i=0;i<n;i++){b.writeInt16LE(L[i]*gain,44+4*i);b.writeInt16LE(R[i]*gain,46+4*i)}
console.log('Stereo 48 kHz. Peak dBFS',20*Math.log10(peak*gain/32768),'rms',20*Math.log10(Math.sqrt(rms/(2*n))*gain/32768))
fs.writeFileSync(__dirname+'/umbra.wav',b)
