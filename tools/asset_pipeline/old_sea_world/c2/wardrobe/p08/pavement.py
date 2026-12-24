"""Author the preview path once. The same cross-section drives placement and the visible mesh."""
import bpy,sys,json
from pathlib import Path
out=Path(sys.argv[sys.argv.index('--')+1])
bpy.ops.wm.read_factory_settings(use_empty=True)
path=[(-30,0),(.64,0),(3.14,.29),(3.82,.29)]
for i in range(5):
    y=.29+i*.06
    z=3.82+i*.645
    path += [(z,y+.06),(z+.645,y+.06)]
path += [(9,.59),(14,0),(40,0)]
points=[(s,z,y) for z,y in path for s in [-22,22]]
faces=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(path)-1)]
m=bpy.data.meshes.new("Paving")
m.from_pydata(points,[],faces)
ob=bpy.data.objects.new("Paving",m)
bpy.context.scene.collection.objects.link(ob)
for name,clr in [("Stone",(.27,.26,.24,1)),("Riser",(.16,.16,.17,1))]:
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    mat.node_tree.nodes.get("Principled BSDF").inputs[0].default_value=clr
    m.materials.append(mat)
for p in m.polygons:
    p.material_index=int(abs(p.normal.z)<.4)
bpy.ops.wm.save_as_mainfile(filepath=str(out/'Paving.blend'))
bpy.ops.export_scene.gltf(filepath=str(out/'Paving.glb'),export_animations=False,export_format='GLB')
(out/'path.json').write_text(json.dumps(path))
