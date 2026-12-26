'use strict'
const entries = [
 ['dew','朝露开关','Blender','把一滴水推过去，苔藓就开花了。',[
  ['dew','朝露'],['revival','苔藓复苏','水滴滚过，枯萎的叶片重新舒展。'],['first-rain','裂土新芽','第一场雨过后，裂缝里钻出新芽。']]],
 ['stitch','针线进度条','Blender','一针走完，进度涨 4%。'],
 ['weather','天气之窗','macOS','在天气卡片上，装两支迷你雨刮器。',[
  ['weather','香港 · 雨刮'],['tokyo','东京 · 除霜','按下除霜键，玻璃上的冰晶慢慢化成水。'],['paris','巴黎 · 雾窗','用指尖画一颗心，再等雾气悄悄回来。']]],
 ['bollard','石墩开关','Blender','一根手指推不动，三根一起试试。'],
 ['eclipse','日全食开关','Blender','把月亮推到太阳前面，天就黑了。'],
 ['press','算力便利店','macOS','让菜单栏吐出一张算力小票。票面用量及费用为模拟数据。'],
 ['kamakura','镰仓夜雨','macOS','播放器淋湿了，得刮一下才能看清歌名。'],
]
const $=s=>document.querySelector(s),hero=$('#heroFilm'),viewer=$('#viewer'),film=$('#film'),contact=$('#contact')
const reduced=matchMedia('(prefers-reduced-motion: reduce)')
let paused=reduced.matches,visible=true,active=-1,hover=null,currentTitle='',resume=false
function icon(button,id,title){
 button.querySelector('use').setAttribute('href','#'+id)
 button.setAttribute('aria-label',title);button.title=title
}
function updateHero(){
 if(paused||!visible||document.hidden||viewer.open||contact.open||hover)hero.pause()
 else hero.play().catch(()=>{})
}
hero.addEventListener('play',()=>icon($('#toggle'),'pause','暂停预览'))
hero.addEventListener('pause',()=>icon($('#toggle'),'play','播放预览'))
function stopHover(){
 if(hover){hover.pause();hover.removeAttribute('src');hover.load();hover.remove();hover=null}
 updateHero()
}
const frame=$('.frame'),deck=$('.deck'),seek=$('#seek'),strip=$('#miniatures')
let timer=0,clock=0,scrub=false,continueAfterSeek=false,opening,gesture=null,quiet=hero.muted
const two=n=>String(n).padStart(2,'0')
const stamp=t=>Math.floor(t/60)+':'+two(Math.floor(t%60))
function wake(){
 frame.classList.remove('idle')
 clearTimeout(timer)
 if(film.paused||scrub||reduced.matches)return
 timer=setTimeout(()=>{
  if(!scrub&&!film.paused&&(!matchMedia('(hover:hover)').matches||!deck.matches(':hover')))frame.classList.add('idle')
 },2000)
}
function updateTime(){
 const length=film.duration,t=film.currentTime
 if(!(length>0&&isFinite(length)))return
 if(!scrub)seek.value=t/length
 seek.parentNode.style.setProperty('--at',100*Number(seek.value)+'%')
 const reading=stamp(t)+' / '+stamp(length)
 if($('#timestamp').textContent!==reading){
  $('#timestamp').textContent=reading
  seek.setAttribute('aria-valuetext',reading)
 }
}
function tick(){
 updateTime()
 if(!film.paused)clock=requestAnimationFrame(tick)
}
function playClip(){
 film.play().catch(e=>{if(e.name!=='AbortError')wake()})
}
function toggleFilm(){if(film.paused)playClip();else film.pause()}
function syncAudio(){
 icon($('#audio'),film.muted?'off':'on',film.muted?'打开声音':'静音')
}
function toggleAudio(){
 if($('#audio').hidden)return
 film.muted=quiet=!film.muted
 syncAudio();wake()
}
film.onplay=()=>{
 icon($('#transport'),'pause','暂停');wake()
 cancelAnimationFrame(clock);tick()
}
film.onpause=()=>{
 icon($('#transport'),'play','播放');wake()
 cancelAnimationFrame(clock);updateTime()
}
film.onloadedmetadata=()=>{
 frame.style.setProperty('--ratio',film.videoWidth/film.videoHeight)
 seek.disabled=false
 updateTime()
}
film.onseeked=updateTime
film.onerror=()=>{
 if(viewer.open&&film.hasAttribute('src')){$('#retry').hidden=false;wake()}
}
$('#retry').onclick=()=>{$('#retry').hidden=true;film.load();playClip()}
$('#transport').onclick=toggleFilm
$('#audio').onclick=toggleAudio
frame.onpointermove=e=>{if(e.pointerType==='mouse')wake()}
deck.onpointerleave=wake
deck.onfocusin=wake
seek.onpointerdown=e=>{
 continueAfterSeek=!film.paused;scrub=true
 seek.setPointerCapture(e.pointerId)
 film.pause()
}
seek.onlostpointercapture=()=>{
 if(!scrub)return
 scrub=false
 if(continueAfterSeek)playClip()
 wake()
}
seek.oninput=()=>{
 if(film.duration>0)film.currentTime=Math.min(film.duration-.001,Number(seek.value)*film.duration)
 updateTime();wake()
}
const expanded=()=>document.fullscreenElement===frame||frame.classList.contains('expanded')
function screenIcon(){
 const big=expanded()
 icon($('#expandFilm'),big?'shrink':'expand',big?'退出全屏':'全屏')
 wake()
}
async function expand(){
 if(document.fullscreenElement===frame)await document.exitFullscreen()
 else if(frame.classList.contains('expanded'))frame.classList.remove('expanded')
 else{
  try{await frame.requestFullscreen()}
  catch{frame.classList.add('expanded')}
 }
 screenIcon()
}
document.addEventListener('fullscreenchange',screenIcon)
$('#expandFilm').onclick=expand
viewer.oncancel=e=>{
 if(expanded()){e.preventDefault();expand()}
}
film.onpointerdown=e=>{
 if(e.isPrimary)gesture={x:e.clientX,y:e.clientY}
}
film.onpointercancel=()=>{gesture=null}
film.onpointerup=e=>{
 if(!gesture||!e.isPrimary)return
 const dx=e.clientX-gesture.x,dy=e.clientY-gesture.y
 gesture=null
 if(!expanded()&&Math.abs(dx)>52&&Math.abs(dx)>Math.abs(dy)*1.6){
  watch(active+(dx<0?1:-1));return
 }
 if(Math.hypot(dx,dy)>10)return
 if(e.pointerType!=='mouse'&&frame.classList.contains('idle'))wake()
 else toggleFilm()
}
for(const [i,[id,name]] of entries.entries()){
 const b=document.createElement('button')
 b.setAttribute('aria-label','查看'+name);b.title=name
 const img=new Image()
 img.alt='';img.src='media/'+id+'.jpg';img.draggable=false
 b.append(img);b.onclick=()=>{if(i!==active)watch(i)}
 strip.append(b)
}
function watch(i,source){
 const fresh=!viewer.open
 let origin=source?.getBoundingClientRect()
 const last=active
 active=(i+entries.length)%entries.length
 const [id,name,,line,variants]=entries[active]
 $('#workname').textContent=name
 $('#edition').textContent=two(active+1)+' / '+two(entries.length)
 for(const [j,b] of Array.from(strip.children).entries())b.setAttribute('aria-current',String(j===active))
 const tabs=$('#versions')
 tabs.replaceChildren()
 if(fresh){
  quiet=hero.muted
  viewer.showModal()
  stopHover()
  film.tabIndex=-1
  film.focus({preventScroll:true})
 }
 function load([file,caption,text]){
  currentTitle=caption?name+' · '+caption:name
  $('#description').textContent=text||line
  for(const b of tabs.children)b.setAttribute('aria-pressed',String(b.textContent===caption))
  scrub=false
  frame.classList.toggle('pearl',['dew','revival','first-rain','bollard','stitch','press'].includes(file))
  $('#audio').hidden=file==='press';$('#retry').hidden=true
  film.muted=quiet;syncAudio()
  frame.style.setProperty('--ratio',file==='press'?1080/1180:1)
  viewer.style.setProperty('--still','url("media/'+file+'.jpg")')
  seek.value=0;seek.disabled=true;seek.parentNode.style.setProperty('--at','0%')
  $('#timestamp').textContent=''
  film.poster='media/'+file+'.jpg'
  film.src='media/'+file+'.mp4'
  playClip();wake()
  opening?.cancel()
  if(reduced.matches||expanded())return
  const rect=frame.getBoundingClientRect()
  let from={opacity:.4,transform:'translateX('+(i>last?12:-12)+'px) scale(.985)'}
  if(origin&&origin.width){
   const x=origin.x+origin.width/2-rect.x-rect.width/2
   const y=origin.y+origin.height/2-rect.y-rect.height/2
   from={opacity:.5,transform:'translate('+x+'px,'+y+'px) scale('+Math.min(1,origin.width/rect.width)+')'}
  }
  opening=frame.animate([from,{opacity:1,transform:'none'}],{duration:origin?420:260,easing:'cubic-bezier(.2,.78,.2,1)'})
  if(origin){
   $('.reel').animate([{opacity:0,transform:'translateY(10px)'},{opacity:1,transform:'none'}],{duration:360,easing:'ease-out'})
   origin=null
  }
 }
 for(const choice of variants||[]){
  const b=document.createElement('button')
  b.textContent=choice[1];b.onclick=()=>{if(b.getAttribute('aria-pressed')!=='true')load(choice)}
  tabs.append(b)
 }
 load(variants?variants[0]:[id])
}
for(const [i,[id,name,tool,line]] of entries.entries()){
 if(i===0)continue
 const b=document.createElement('button')
 b.className='tile';b.setAttribute('aria-label','播放'+name)
 b.innerHTML='<span class="art"><img alt="" loading="lazy" src="media/'+id+'.jpg"><span class="play"><svg><use href="#play"/></svg></span></span><span class="meta"><span><span class="name">'+name+'</span><span class="detail">'+line+'</span></span><span class="kind">'+tool+'</span></span>'
 b.onclick=()=>watch(i,art)
 const art=b.firstElementChild
 b.onpointerenter=e=>{
  if(e.pointerType!=='mouse'||reduced.matches||viewer.open||contact.open||document.body.classList.contains('rows'))return
  stopHover()
  const clip=document.createElement('video')
  clip.muted=true;clip.playsInline=true;clip.loop=true
  clip.onplaying=()=>clip.classList.add('running')
  clip.src='media/'+id+'.mp4';art.insertBefore(clip,art.lastElementChild)
  hover=clip;updateHero();clip.play().catch(()=>{})
 }
 b.onpointerleave=()=>{if(art.contains(hover))stopHover()}
 $('#works').append(b)
}
$('#workCount').textContent=String(entries.length-1).padStart(2,'0')
$('#watch').onclick=hero.onclick=()=>watch(0,$(".stage"))
$('#toggle').onclick=()=>{paused=!hero.paused;updateHero()}
$('#speaker').onclick=()=>{
 hero.muted=!hero.muted
 icon($('#speaker'),hero.muted?'off':'on',hero.muted?'打开声音':'关闭声音')
 if(!hero.muted){paused=false;updateHero()}
}
$('#forward').onclick=()=>watch(active+1)
$('#prev').onclick=()=>watch(active-1)
document.addEventListener('keydown',e=>{
 if(!viewer.open||contact.open||e.metaKey||e.ctrlKey||e.altKey)return
 if(e.target===seek&&e.key.startsWith('Arrow')){
  e.preventDefault()
  const delta=['ArrowDown','ArrowLeft'].includes(e.key)?-.25:.25
  if(film.duration)film.currentTime=Math.min(film.duration-.001,Math.max(0,film.currentTime+delta))
  wake();return
 }
 if(e.code==='Space'&&e.target.closest('button')&&e.target.matches(':focus-visible'))return
 switch(e.code){
  case 'Space': case 'KeyK':toggleFilm();break
  case 'KeyM':toggleAudio();break
  case 'KeyF':expand();break
  case 'ArrowLeft':watch(active-1);break
  case 'ArrowRight':watch(active+1);break
  default:return
 }
 e.preventDefault()
})
viewer.addEventListener('click',e=>{
 if(e.target.matches('.screen,.exhibit,.mast,.reel')&&!expanded())viewer.close()
})
viewer.onclose=()=>{
 if(viewer.open)return
 opening?.cancel();scrub=false;active=-1
 film.pause();film.removeAttribute('src');film.removeAttribute('poster');film.load()
 clearTimeout(timer);cancelAnimationFrame(clock)
 frame.classList.remove('idle','expanded')
 viewer.style.removeProperty('--still')
 currentTitle='';updateHero()
}
document.querySelectorAll('dialog').forEach(d=>{
 d.querySelector('[data-close]').onclick=()=>d.close()
 d.onclick=e=>{const r=d.getBoundingClientRect();if(e.target===d&&(e.clientX<r.left||e.clientX>r.right||e.clientY<r.top||e.clientY>r.bottom))d.close()}
})
const address=$('#address').textContent
function inquiry(type){
 const custom=type==='custom'
 for(const b of contact.querySelectorAll('[data-mode]'))b.setAttribute('aria-pressed',String(b.dataset.mode===type))
 $('#custom').hidden=!custom
 $('#rights').hidden=custom
 $('#ref').hidden=!currentTitle
 $('#ref').textContent=(custom?'参考作品 · ':'申请作品 · ')+currentTitle
 const title=(custom?'项目定制咨询':'商业授权申请')+' · '+(currentTitle||'高亮一下')
 const lines=custom?['你好，我想委托你做一个项目。',currentTitle?'参考作品  '+currentTitle:'','项目介绍  ','想实现的效果  ','希望交付的时间  ','预算范围（选填）  ']
  :['你好，我想申请将你的作品用于商业项目。','作品名称  '+currentTitle,'申请人或公司  ','使用场景  ','发布平台及使用范围  ','授权期限  ','是否需要修改  ']
 $('#email').href='mailto:'+address+'?subject='+encodeURIComponent(title)+'&body='+encodeURIComponent(lines.filter(Boolean).join('\r\n'))
}
for(const b of contact.querySelectorAll('[data-mode]'))b.onclick=()=>inquiry(b.dataset.mode)
for(const button of document.querySelectorAll('[data-contact]'))button.onclick=()=>{
 resume=viewer.open&&!film.paused
 film.pause()
 inquiry(button.dataset.contact)
 contact.showModal()
 stopHover()
}
$('#copy').onclick=async()=>{
 try{
  await navigator.clipboard.writeText(address)
  $('#copy').textContent='已复制'
 }catch{
  const range=document.createRange()
  range.selectNodeContents($('#address'))
  getSelection().removeAllRanges()
  getSelection().addRange(range)
  $('#copy').textContent='请手动复制'
 }
}
contact.onclose=()=>{
 $('#copy').textContent='复制邮箱'
 if(viewer.open&&resume)film.play().catch(()=>{})
 updateHero()
}
document.querySelectorAll('.layouts button').forEach((button,i,group)=>button.onclick=()=>{
 document.body.classList.toggle('rows',i===1)
 group.forEach(b=>b.setAttribute('aria-pressed',String(b===button)))
})
let resumeOnReturn=false
document.addEventListener('visibilitychange',()=>{
 if(document.hidden){
  resumeOnReturn=viewer.open&&!film.paused
  film.pause()
 }else if(resumeOnReturn&&viewer.open&&!contact.open)playClip()
 updateHero()
})
new IntersectionObserver(([e])=>{visible=e.isIntersecting;updateHero()},{threshold:.15}).observe(hero)
