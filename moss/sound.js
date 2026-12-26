// Five-second stereo Foley: filtered fern rustle, capillary ticks, pitched drops.
// Frequencies, envelopes and stereo pan are all locked to the Blender timeline.
const fs=require('node:fs'), hz=48000, count=hz*5, tau=Math.PI*2;
const L=new Float64Array(count),R=new Float64Array(count);
let state=11289;
const random=()=>((state=(Math.imul(state,1664525)+1013904223)>>>0)/4294967296);
function write(at,duration,pan,fn) {
  for(let i=0;i<duration*hz;i++) {
    const t=i/hz,k=(i+Math.round(at*hz)+count)%count, v=fn(t,i);
    const p=typeof pan==='function'?pan(t):pan;
    L[k]+=v*Math.sqrt(.5-p*.5);R[k]+=v*Math.sqrt(.5+p*.5);
  }
}
function drop(at,hz0,sweep,amp,d,pan) {
  let phase=0;
  write(at,d*10,pan,t=>{
    phase+=tau*hz0*(1+sweep*(1-Math.exp(-t/(d*.72))))/hz;
    const gain=amp*(1-Math.exp(-t*1400))*Math.exp(-t/d);
    return gain*(Math.sin(phase)+.16*Math.sin(2.01*phase)*Math.exp(-t*56)+.06*Math.sin(3.12*phase));
  });
}
function leaves(at,length,amp,pan,lo,hi) {
  let low=0,high=0;
  write(at,length,pan,t=>{
    const v=random()*2-1;
    high+=hi*(v-high);low+=lo*(v-low);
    return (high-low)*amp*Math.sin(Math.PI*t/length)**2*(.83+.17*Math.sin(t*98));
  });
}
for(let k=0;k<2;k++) {
  const a=k*2.5, d=k===0?1:-1, start=-.54*d,end=-start;
  leaves(a+.207,.22,.066,start,.016,.22);
  drop(a+.283,k?680:810,-.72,.26,.022,start);
  drop(a+.31,175,-.43,.22,.049,start);
  drop(a+.419,390,.84,.145,.027,start);
  leaves(a+.35,.80,.12,t=>d*(t/.8-.5),.003,.054);
  leaves(a+.42,.70,.066,t=>d*(t/.7-.5),.084,.35);
  for(let j=0;j<58;j++){
    const f=random();
    leaves(a+.47+.57*f,.006+.027*random(),.033+random()*.06,d*(f-.5),.12,.66);
  }
  for(let j=0;j<6;j++)
    drop(a+.52+j*.08+random()*.035,(k?1320:740)*Math.pow(2,d*j/10),.44,.025+random()*.04,.012,d*(j/5-.5));
  // Deeper impact followed by a small, bright elastic after-note.
  drop(a+1.093,k?290:390,-.66,.23,.047,end);
  drop(a+1.125,k?396:540,1.15,.31,.042,end);
  drop(a+1.18,k?115:163,-.39,.15,.04,end);
  leaves(a+1.034,.26,.14,end,.09,.57);
  for(let j=0;j<10;j++) {
    const r=random();
    drop(a+1.216+r*.61,800+random()*2800,.45,.038+random()*.04,.009+random()*.011,end+(random()-.5)*.35);
  }
  drop(a+1.35,k?500:960,.36,.114,.03,end);
  if(!k){
    // Short paired birdsong on the bright side.
    for(const [offset,f0,len] of [[1.58,2840,.123],[1.73,3360,.162],[2.02,2950,.095]]){
      let phase=0;
      write(offset,len,-.62,t=>{
        const f=t/len;
        phase+=tau*(f0+700*Math.sin(f*4.5)+56*Math.sin(47*f))/hz;
        return .016*Math.sin(phase)*Math.sin(Math.PI*f)**2
      });
    }
  }
}
for(const side of [-1,1])for(let j=0;j<10;j++)leaves(j*.5,1.4,.018,side,.003,.032);
// Wrap the reflections through the seam so there is no abrupt tail cut.
const A=L.slice(),B=R.slice();
for(const [delay,level] of [[.016,.109],[.032,.069],[.051,.052],[.077,.037],[.123,.023],[.16,.016]]){
  for(let i=0;i<count;i++){
    const j=(i+count-Math.round(delay*hz))%count;
    L[i]+=B[j]*level; R[i]+=A[(j+24)%count]*level;
  }
}
let peak=0;
for(let i=0;i<count;i++)peak=Math.max(peak,Math.abs(L[i]),Math.abs(R[i]));
const data=Buffer.alloc(44+count*4);
data.write('RIFF');data.writeUInt32LE(data.length-8,4);data.write('WAVEfmt ',8);
data.writeUInt32LE(16,16);data.writeUInt16LE(1,20);data.writeUInt16LE(2,22);data.writeUInt32LE(hz,24);
data.writeUInt32LE(hz*4,28);data.writeUInt16LE(4,32);data.writeUInt16LE(16,34);
data.write('data',36);data.writeUInt32LE(count*4,40);
for(let i=0;i<count;i++){
  data.writeInt16LE(L[i]*25600/peak,44+i*4);data.writeInt16LE(R[i]*25600/peak,46+i*4);
}
fs.writeFileSync(__dirname+'/dew.wav',data);
