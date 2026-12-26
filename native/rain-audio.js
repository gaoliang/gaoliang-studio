// Create a loopable stereo field of filtered noise and resonant raindrop impacts.
// Run with node from the repo root. No recording, network, or microphone required.
const fs = require('node:fs');
const rate = 44100, count = rate * 36;
let seed=828;
function random(){return (seed=Math.imul(seed,1664525)+1013904223>>>0)/4294967296}
const track = [new Float32Array(count),new Float32Array(count)];
let far=0,deep=0;
const hiss=[0,0], mid=[0,0], bass=[0,0];
const tau=2*Math.PI;
for(let i=-rate;i<count;i++){
  const k=tau*i/count;
  const wind=.79+.1*Math.sin(k*3)+.05*Math.sin(k*7+.32)+.05*Math.sin(k*5+2.62);
  far+=.02*(random()-.5-far);deep+=.005*(far-deep);
  for(let c=0;c<2;c++){
    const w=random()-.5;
    hiss[c]+=.52*(w-hiss[c]); mid[c]+=.15*(w-mid[c]); bass[c]+=.032*(mid[c]-bass[c]);
    if(i>=0)track[c][i]=wind*(.18*hiss[c]+.39*mid[c]+.63*bass[c]+.75*far+.9*deep);
  }
}
for(let i=0;i<12500;i++){
 const t=Math.floor(random()*count), pan=random()*1.4+.08;
 const f=450+Math.pow(random(),1.4)*4200, tail=.003+random()*.012;
 const gain=(.007+.18*Math.pow(random(),6))*(f>2500?.6:1);
 let lp=0;
 for(let j=0;j<rate*tail*4;j++){
  const dt=j/rate;
  lp+=.6*(random()-.5-lp);
  const val=(.48*Math.sin(tau*f*dt*(1+dt*1.6))+1.9*lp)*gain*Math.exp(-dt/tail)*Math.min(dt/.0006,1);
  track[0][(t+j)%count]+=val*Math.cos(pan);
  track[1][(t+j)%count]+=val*Math.sin(pan);
 }
}
const out=Buffer.alloc(44+count*4);
out.write("RIFF");out.writeUInt32LE(out.length-8,4);out.write("WAVEfmt ",8);out.writeUInt32LE(16,16);
[1,2].forEach((x,i)=>out.writeUInt16LE(x,20+2*i));
out.writeUInt32LE(rate,24);out.writeUInt32LE(rate*4,28);out.writeUInt16LE(4,32);out.writeUInt16LE(16,34);
out.write('data',36);out.writeUInt32LE(count*4,40);
for(let i=0;i<count;i++)for(let c=0;c<2;c++)out.writeInt16LE(Math.tanh(track[c][i]*1.38)*32767,44+i*4+c*2);
fs.writeFileSync('assets/rain.wav',out);
