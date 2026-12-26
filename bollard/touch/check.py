"""Reopen the saved scene, evaluate the shot and check the base and contact constraints."""
import bpy,json,math
from pathlib import Path
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view
s=bpy.context.scene
assert (s.frame_end,s.render.fps,s.render.fps_base)==(360,60,1)
h=bpy.data.objects['Granite slider']
def pose(f):
    s.frame_set(f)
    out=[]
    for o in s.objects:
        out.append(float(o.hide_render))
        if o.hide_render:continue
        out.extend(x for row in o.matrix_world for x in row)
    for m in bpy.data.materials:
        if not m.node_tree:continue
        for n in m.node_tree.nodes:
            if n.type=='BSDF_PRINCIPLED':out.extend([n.inputs['Emission Strength'].default_value,*n.inputs['Base Color'].default_value])
    return out
a=pose(1);b=pose(361)
assert len(a)==len(b)
err=max(abs(x-y) for x,y in zip(a,b))
assert err<.00001,err
r=1.19;x0=1.735
pos=[];air=[];margin=1;impacts=[]
for t in range(361):
    s.frame_set(t+1);x=h.location.x
    pos.append(x)
    assert abs(h.rotation_euler.y)<1.e-8
    air.append(abs(h.location.z-1.4-.414))
    c=world_to_camera_view(s,s.camera,h.location)
    radius=r/s.camera.data.ortho_scale
    margin=min(margin,min(c.x,1-c.x,c.y,1-c.y)-radius)
    if t in (52,227,246,336):
        impacts.append([t+1,round(x,5),round(h.location.z,5)])
assert max(air)<.00001 and margin>.07
assert abs(pos[227]-x0)<.00001 and abs(pos[336]+x0)<.00001
assert all("Arrow" not in ob.name and "Flagstone" not in ob.name for ob in s.objects)
assert all(i.packed_file for i in bpy.data.images if i.source=='FILE')
info=dict(closure=err,max_air_gap=max(air),min_screen_margin=margin,key_positions=impacts)
print(info)
Path(bpy.path.abspath('//qa/geometry.json')).write_text(json.dumps(info,indent=2))
