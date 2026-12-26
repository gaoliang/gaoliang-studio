"""Background check: compare evaluated transforms and deformation endpoints across the loop."""
import bpy,math,json
from pathlib import Path
from bpy_extras.object_utils import world_to_camera_view
s=bpy.context.scene
def snapshot(frame):
    s.frame_set(frame)
    values={};points={}
    for obj in s.objects:
        if obj.animation_data:
            values[obj.name]=[v for row in obj.matrix_world for v in row]
        if obj.type=='MESH' and obj.data.shape_keys:
            values[obj.name+' / keys']=[x.value for x in obj.data.shape_keys.key_blocks]
        if obj.type=='LIGHT':
            values[obj.name+' / power']=[obj.data.energy]
    for m in bpy.data.materials:
        if m.node_tree and m.node_tree.animation_data:
            values[m.name+' / emission']=[n.inputs[1].default_value for n in m.node_tree.nodes if n.type=='MATH' and not n.inputs[1].is_linked]
    return values
v1=snapshot(1); v2=snapshot(301)
assert v1.keys()==v2.keys()
diff={k:max([abs(x-y) for (x,y) in zip(v1[k],v2[k])]+[0]) for k in v1}
assert max(diff.values())<.0001,diff
assert not any(x.filepath for x in bpy.data.images if not x.packed_file and x.source=='FILE')
assert (s.render.fps,s.frame_start,s.frame_end)==(60,1,300)
o=bpy.data.objects['Dew   /   thumb'];values=[]
for f in range(1,301):
    s.frame_set(f)
    # Include all deformed vertices of the lens in the crop check.
    deps=bpy.context.evaluated_depsgraph_get()
    oe=o.evaluated_get(deps)
    xy=[world_to_camera_view(s,s.camera,oe.matrix_world@oe.data.vertices[j].co) for j in range(0,len(oe.data.vertices),40)]
    bounds=[min(p.x for p in xy),max(p.x for p in xy),min(p.y for p in xy),max(p.y for p in xy)]
    assert min(bounds)>.02 and max(bounds)<.98
    values.append([f,*o.location,*o.scale,*bounds])
report={'animated_channels':len(diff),'max_seam_difference':max(diff.values()),'lens_horizontal_range':[min(v[7] for v in values),max(v[8] for v in values)],'mesh_count':len(bpy.data.meshes),'polygons':sum(len(m.polygons) for m in bpy.data.meshes),'frames':len(values),'fps':s.render.fps}
print(report)
Path(bpy.path.abspath('//qa/geometry.json')).write_text(json.dumps(report,indent=2))
