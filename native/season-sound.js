// Short, seamless ambiences. Tokyo has a distant wind, a relay click and
// droplets. Paris has soft rain and the friction of a finger on wet glass.
const fs=require('node:fs');
if(!fs.existsSync('assets/rain.wav')) require('./rain-audio.js');
const frost=process.argv[2]==='Tokyo', source=fs.readFileSync('assets/rain.wav');
const hz=44100, length=11.2, n=Math.round(length*hz), fade=Math.round(0.65*hz);
const output=Buffer.alloc(44+4*n);
source.copy(output,0,0,44);
output.writeUInt32LE(output.length-8,4);output.writeUInt32LE(n*4,40);
let seed=61098;
const noise=()=>((seed=(Math.imul(seed,1664525)+1013904223)>>>0)/2147483648-1);
const read=(i,c)=>source.readInt16LE(44+i*4+c*2)/32768;
const smooth=x=>{x=Math.min(1,Math.max(0,x));return x*x*(3-2*x)};
const tau=Math.PI*2;
for(let c=0;c<2;c++) {
  const signal=new Float32Array(n+fade);
  let bass=0,mid=0,slow=0,cold=0;
  for(let i=0;i<signal.length;i++) {
    const t=i/hz, phase=tau*t/length;
    const hiss=noise();
    bass+=.02*(hiss-bass);slow+=.005*(bass-slow);mid+=.152*(hiss-mid);
    cold+=.084*(read(i,c)-cold);
    let sound=(bass-slow)*(.23+.051*Math.sin(phase*2)+.041*Math.cos(phase*3+c));
    if(frost) {
      sound+=cold*.17;
      for(const start of [.5,.537,4.68]) {
        const a=t-start;
        if(a>=0 && a<.08) sound+=(hiss*.088+Math.sin(tau*740*a)*.078)*Math.exp(-a*118);
      }
      const power=smooth((t-.54)/.49)*(1-smooth((t-4.5)/1.3));
      sound+=power*(.009*Math.sin(tau*119*t)+.018*mid);
      for(const start of [3.97,4.65,5.25,5.875]) {
        const a=t-start;
        if(a>=0 && a<.28) sound+=.061*Math.exp(-a*34)*Math.sin(tau*((460+40*start)*a+3800*a*a));
      }
    } else {
      const u=Math.min(1,Math.max(0,(t-.46)/3.75));
      const pressure=smooth(u*14)*smooth((1-u)*13)*(.67+.27*Math.cos(u*19));
      const pan=.7+(c?1:-1)*.25*Math.sin(u*tau+Math.PI);
      sound+=cold*.52+read(i,c)*.14+pressure*pan*(mid*.17+hiss*.018);
    }
    signal[i]=sound;
  }
  for(let i=0;i<n;i++){
    const x=smooth(i/fade)*Math.PI/2;
    const value=signal[i]*Math.sin(x)+(i<fade?signal[i+n]*Math.cos(x):0);
    output.writeInt16LE(Math.round(Math.tanh(1.45*value)*32767),44+i*4+c*2);
  }
}
fs.writeFileSync(process.argv[3],output);
