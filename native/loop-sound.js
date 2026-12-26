// Mix the local rain recording across the loop boundary at equal power.
// Only the movie gets the quiet rubber and button sounds.
const fs=require('node:fs');
if(!fs.existsSync('assets/rain.wav')) require('./rain-audio.js');
const input=fs.readFileSync('assets/rain.wav'),rate=44100;
const count=Math.round(11.2*rate),overlap=Math.round(.7*rate);
const output=Buffer.alloc(44+count*4);
input.copy(output,0,0,44);
output.writeUInt32LE(output.length-8,4);output.writeUInt32LE(output.length-44,40);
let seed=612,low=0,mid=0,slow=0;
const noise=()=>((seed=(Math.imul(seed,1664525)+1013904223)>>>0)/4294967296-.5);
const read=(n,c)=>input.readInt16LE(44+n*4+c*2)/32768;
const tau=Math.PI*2;
for(let i=0;i<count;i++){
  const u=Math.min(1,i/overlap),theta=u*u*(3-2*u)*Math.PI/2;
  const t=i/rate,w=noise();
  low+=.032*(w-low);mid+=.19*(w-mid);slow+=.009*(low-slow);
  let effect=0,pan=0;
  for(const start of [.42,5.86]){
    const a=t-start;
    if(a>=-.09&&a<0){
      const q=a+.09;
      effect+=(.092*Math.sin(tau*430*q)+.065*Math.sin(tau*1090*q)+w*.14)*Math.exp(-q*90);
      pan=.32
    }
    if(a<0||a>=1.72)continue;
    const travel=a<.718?a/.718:1-(a-.718)/.842;
    const speed=Math.max(0,Math.sin(Math.PI*travel));
    pan=.24*(2*travel-1);
    effect+=speed*(.46*(low-slow)+.21*(mid-low)+.015*Math.sin(tau*(93*a+4*a*a)));
    for(const edge of [0,.718,1.56]){
      const q=a-edge;
      if(q>=0&&q<.15)effect+=Math.exp(-q*35)*(.076*Math.sin(tau*(135*q-185*q*q))+low*.37);
    }
  }
  for(let c=0;c<2;c++){
    const rain=read(i,c)*Math.sin(theta)+(i<overlap?read(count+i,c)*Math.cos(theta):0);
    const v=1.12*rain+effect*(c?1+pan:1-pan);
    output.writeInt16LE(Math.round(32767*Math.tanh(v)),44+4*i+c*2)
  }
}
fs.writeFileSync(process.argv[2],output)
