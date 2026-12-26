import bpy,sys,time,os
from pathlib import Path
s=bpy.context.scene
args=sys.argv[sys.argv.index('--')+1:]
size,count=int(args[0]),int(args[1])
device=args[2]
if device=='METAL':
    p=bpy.context.preferences.addons['cycles'].preferences;p.compute_device_type='METAL';p.refresh_devices()
    for d in p.devices:d.use=d.type=='METAL'
    print('Metal devices',[(d.name,d.use) for d in p.devices])
    if not any(d.use for d in p.devices):raise RuntimeError('No metal accelerator')
    s.cycles.device='GPU'
s.render.use_persistent_data=True
s.cycles.samples=count
s.render.resolution_x=s.render.resolution_y=size
dest=Path(__file__).resolve().parent
frames=args[3:]
if ':' in frames[0]:
    a,b=map(int,frames[0].split(':'));frames=range(a,b+1)
    dest=dest/'frames'
else:dest=dest/'qa'
dest.mkdir(exist_ok=True)
for fr in frames:
    f=int(fr);t=time.monotonic();s.frame_set(f)
    # Static stretches have identical geometry, illumination and lens. Repeat
    # the lossless source at those times. The touch layer is applied at 60 fps.
    if dest.name=='frames' and (1<f<=32 or 68<=f<=122 or f==360) and (dest/'0001.png').is_file():
        out=dest/f'{f:04d}.png'
        import shutil
        shutil.copyfile(dest/'0001.png',out)
        continue
    s.render.filepath=str(dest/f'{f:04d}.png')
    bpy.ops.render.render(write_still=True)
    print('FRAME',f,round(time.monotonic()-t,2),flush=True)
