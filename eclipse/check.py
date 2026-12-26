"""Verify closure and coincidence of the moon and photosphere."""
import bpy, json
from pathlib import Path
s=bpy.context.scene
assert (s.render.fps,s.render.fps_base,s.frame_start,s.frame_end)==(60,1,1,300)
assert all(im.packed_file for im in bpy.data.images if im.source=='FILE')
moon=bpy.data.objects['Moon  /  sliding thumb']
sun=bpy.data.objects['Sun  /  photosphere']
def sample(frame):
    s.frame_set(frame)
    a=[z for obj in s.objects for row in obj.matrix_world for z in row]
    for m in bpy.data.materials:
        for node in m.node_tree.nodes:
            if node.type=='MIX_RGB':a.append(node.inputs[0].default_value)
            if node.type=='EMISSION':a.append(node.inputs[1].default_value)
    return a
a,b=sample(1),sample(301)
seam=max(abs(u-v) for u,v in zip(a,b))
assert seam<1.e-5,seam
pos=[]
for f in range(1,302):
    s.frame_set(f)
    pos.append(moon.location.x)
    assert abs(moon.location.x)+1.45 < s.camera.data.ortho_scale/2 and abs(moon.location.y)<1e-6
assert abs(pos[150]-sun.location.x)<1.e-6
assert max(abs(a-b) for a,b in zip(pos,pos[1:]))<.07
r=dict(closure=seam,frames=s.frame_end,seconds=5,framerate=s.render.fps,
       full_cover_samples=sum(abs(v-sun.location.x)<.008 for v in pos),peak_pixels_per_frame=max(abs(a-b) for a,b in zip(pos,pos[1:]))*1080/s.camera.data.ortho_scale)
print(r);Path(bpy.path.abspath('//qa/check.json')).write_text(json.dumps(r,indent=2))
