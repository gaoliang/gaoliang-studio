"""Test all progress readouts and the rigid needle's intersections with the fabric."""
import bpy,json,math
from pathlib import Path
from mathutils import Vector as V
from bpy_extras.object_utils import world_to_camera_view
root=Path(__file__).parent
s=bpy.context.scene
t=json.loads((root/'timing.json').read_text())
assert s.frame_start==1 and s.frame_end==t['n']==540 and s.render.fps/s.render.fps_base==60
assert (s.render.resolution_x,s.render.resolution_y)==(1080,1080)
starts=t['starts'];dur=t['dur'];frames=t['n'];held=t['held']
marks=[starts[i]+(round(dur[i]*.944) if i in held else 0) for i in range(25)]
steel=bpy.data.objects['Needle   /   action']
needle=bpy.data.objects['Needle   /   forged eye and tapered point']
hits=[];data={i:[] for i in held}
min_clearance=1
for f in range(1,frames+1):
    s.frame_set(f)
    shown=[o for o in bpy.data.collections['04   Progress / tabular figures'].objects if not o.hide_render]
    done=sum(m<=f for m in marks)
    assert len(shown)==1 and ('   '+str(done*4)+'%') in shown[0].name,(f,shown)
    count=sum(not o.hide_render for o in bpy.data.collections['02   Satin / 25 stitches'].objects)
    assert count in [done,done+1],(f,count,done)
    for thread in bpy.data.collections["03   Steel / punch needle"].objects:
        if thread.name.startswith("Eye / free") and not thread.hide_render:
            geo=thread.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
            for k in range(0,len(geo.vertices),21):
                point=geo.vertices[k].co
                if point.z<.25:continue
                q=world_to_camera_view(s,s.camera,point)
                min_clearance=min(min_clearance,q.x,1-q.x,q.y,1-q.y)
    if not needle.hide_render:
        i=min(24,sum(f>=x for x in starts)-1)
        assert i in held,i
        P=steel.matrix_world.translation
        E=steel.matrix_world@V((0,0,2.19))
        tail=steel.matrix_world@V((0,0,2.361))
        assert abs((E-P).length-2.19)<.00001
        for point in [P,tail]:
            if point.z < 0: continue
            q=world_to_camera_view(s,s.camera,point)
            min_clearance=min(min_clearance,q.x,1-q.x,q.y,1-q.y)
        data[i].append((f,P.z,E.z,tail.z))
        if min(P.z,tail.z)<.352<max(P.z,tail.z):
            pos=P.lerp(tail,(.352-P.z)/(tail.z-P.z))
            d=1 if (f-starts[i])<dur[i]*.4 else -1
            target=V(((i-12)*.244+.032*d,d*(.271 if i in [0,24] else .382),.352))
            hits.append((f,(pos-target).length))
print("clearance",min_clearance,"deviation",max(hits,key=lambda x:x[1]))
assert min_clearance>.015 and max(x[1] for x in hits)<.00002
strokes=[]
for i,keys in data.items():
    a=next(f for f,p,e,h in keys if p>.352)
    b=next(f for f,p,e,h in keys if h>.352)
    c=next(f for f,p,e,h in keys if f>b and p<.352)
    d=next(f for f,p,e,h in keys if f>c and h<.352)
    assert a<b<c<d<marks[i]
    strokes.append([i+1,a,b,c,d,marks[i]])
# Test an unobstructed line through the eye and a blocked line through the shaft.
local=needle.evaluated_get(bpy.context.evaluated_depsgraph_get())
def ray(x,z):
    return local.ray_cast((x,-1,z),(0,1,0))[0]
assert not ray(0,2.19) and ray(0,1.65) and ray(.036,2.19)
results={'frames':frames,'visible_strokes':strokes,'readouts':len(marks)+1,'min_margin':min_clearance,'max_hole_error':max(x[1] for x in hits),'open_eye':True,'marks':marks}
print(results)
(root/'qa'/'inspection.json').write_text(json.dumps(results,indent=2))
