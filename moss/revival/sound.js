// Time-compressed rustle, damped meniscus and soil crackle.
const mode=process.argv[2], clay=mode==="02"
if(!["01","02"].includes(mode))throw Error("choose 01 or 02")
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
// Gesture. Travel follows the smooth minimum-jerk path in water.py.
function panAt(t) {
    const u=Math.max(0,Math.min(1,(t-.31)/1.66))
    return .98*(u**3*(10-15*u+6*u*u)-.5)
}
drop(.198,720,-.53,.17,.027,-.52)
drop(.24,232,-.44,.117,.047,-.47)
leaves(.23,1.84,.087,t=>panAt(t+.23),.002,.069)
leaves(.39,1.39,.031,t=>panAt(t+.39),.039,.26)
for(let j=0;j<113;j++){
    const t=.28+random()*1.77
    const q=.33+.6*Math.sin(Math.PI*(t-.28)/1.77)
    leaves(t,.009+.039*random(),q*(.024+.044*random()),panAt(t),.123,.61)
}
for(let j=0;j<10;j++){
    const t=.54+1.4*random()
    drop(t,610+random()*1490,.28,.021+random()*.031,.011+.005*random(),panAt(t)-.13)
}
drop(1.94,384,-.491,.214,.055,.55)
drop(1.991,548,.665,.185,.062,.54)
drop(2.044,122,-.39,.085,.058,.45)
leaves(1.89,.264,.084,.52,.063,.455)
if(clay){
    const sprouts=JSON.parse(fs.readFileSync(__dirname+"/02/qa/checked.json")).seed_times
    for(let [j,[name,wet,start]] of sprouts.entries()){
        const p=[-.61,-.39,-.24,.015,-.56][j]
        for(let k=0;k<25;k++){
            const t=start+.19+random()*.68
            leaves(t,.009+random()*.026,.031+random()*.035,p,.186,.746)
        }
        leaves(start+.57,.61,.032,p,.017,.30)
        drop(start+.36,279+j*43,-.54,.028,.012,p)
    }
}else{
    for(let j=0;j<112;j++){
        const t=1.205+random()*2.718
        leaves(t,.04+random()*.128,.006+random()*.021,-.74+random()*1.18,.076,.442)
    }
    for(const [offset,f0,len] of [[2.83,2730,.141],[3.025,3210,.177],[3.63,2665,.102]]){
        let phase=0
        write(offset,len,-.46,t=>{
            const u=t/len
            phase+=tau*(f0+644*Math.sin(u*4.1)+66*Math.sin(53*t))/hz
            return .0082*Math.sin(phase)*Math.sin(Math.PI*u)**2
        })
    }
}
for(const p of [-.9,.9])leaves(0,5,.021,p,.0018,.032)
const A=L.slice(),B=R.slice()
for(const [delay,level] of [[.018,.093],[.033,.057],[.056,.038],[.081,.026],[.13,.019]]){
    let lag=Math.round(delay*hz)
    for(let i=lag;i<count;i++){
        L[i]+=B[i-lag]*level;R[i]+=A[i-lag]*level
    }
}
for(let i=0;i<count;i++){
    const taper=Math.max(0,Math.min(1,i/(hz*.056),(count-1-i)/(hz*.233)))
    L[i]*=taper; R[i]*=taper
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
fs.writeFileSync(__dirname+'/'+mode+'/dew.wav',data);
