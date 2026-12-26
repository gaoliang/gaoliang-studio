"""Validate the stored Cycles rig against the per-frame drop ledger."""
from pathlib import Path
import bpy,bmesh,json,math
from bpy_extras.object_utils import world_to_camera_view
s=bpy.context.scene
folder=Path(bpy.data.filepath).parent
water=json.loads((folder/'water.json').read_text())
lens=bpy.data.objects['Dew   /   thumb']
assert (s.frame_start,s.frame_end,s.render.fps)==(1,300,60)
assert len(water['frames'])==300
assert all(im.packed_file for im in bpy.data.images if im.source=='FILE')
margin=1;err=0;rendererr=0;prev=water['initial']
xs=[];ratios=[]
for f,w in enumerate(water['frames'],1):
    s.frame_set(f)
    err=max(err,abs(w['bed']+w['free']-water['initial']))
    assert 0<w['free']<=prev+1e-9 and w['bed']>=0
    prev=w['free'];xs.append(lens.location.x)
    ratios.append(lens.matrix_world.to_3x3().determinant()/w['free'])
    if f in (1,18,41,60,68,72,93,116,123,131,203,259,300):
        o=lens.evaluated_get(bpy.context.evaluated_depsgraph_get())
        bm=bmesh.new();bm.from_mesh(o.data);bm.transform(o.matrix_world)
        assert all(e.is_manifold for e in bm.edges)
        vol=bm.calc_volume(signed=True)
        assert vol>0
        rendererr=max(rendererr,abs(vol/w['free']-1))
        locs=[world_to_camera_view(s,s.camera,v.co) for i,v in enumerate(bm.verts) if i%40==0]
        margin=min(margin,min(min(p.x,p.y,1-p.x,1-p.y) for p in locs))
        bm.free()
assert err<1e-8 and rendererr<.002 and margin>.034
assert max(ratios)/min(ratios)<1.00001
assert xs[0]<-1.46 and xs[-1]>1.46
sprouts=[(o.name,round(o['first_moisture'],3),round(o['emergence'],3)) for o in s.objects if 'emergence' in o]
assert all(a<b<4 for _,a,b in sprouts)
assert len(sprouts)==(5 if folder.name=='02' else 0)
summary=dict(mode=folder.name,water_balance_abs_error=err,mesh_volume_max_relative_error=rendererr,
    remaining_percent=100*prev/water['initial'],min_frame_margin=margin,seed_times=sprouts)
print(summary)
(folder/'qa').mkdir(exist_ok=True)
(folder/'qa'/'checked.json').write_text(json.dumps(summary,indent=2))
