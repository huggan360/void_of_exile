"""A native voxel travelling magician's bookcase, with star inlays and candles."""
import importlib.util
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('world_model_tools', ROOT/'tools/surface/make_world_props.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
out = ROOT/'props/legacy/library'
out.mkdir(parents=True,exist_ok=True)
m.OUT = str(out)
model = m.Model()
f = m.FOOT
# A curved stepped roof, carved oak uprights and four shelves of books.
model.box(-22,22,f,f+3,-5,5,m.STONE,1)
model.box(-21,21,f+4,f+6,-4,4,m.OAK,2)
model.box(-21,-18,f+6,f+43,-4,4,m.OAK,3)
model.box(18,21,f+6,f+43,-4,4,m.OAK,4)
model.box(-18,18,f+6,f+43,3,4,m.WOOD,5)
for shelf in range(4):
 y=f+7+shelf*9
 model.box(-19,19,y,y+1,-4,4,m.OAK,10+shelf)
 x=-17
 for book in range(11):
  width=2 if book%3 else 3
  height=5+((book+shelf)%3)
  palette=[[(75,81,118),(92,99,140)],[(92,124,111),(74,104,96)],[(140,78,87),(119,65,75)],[(163,128,71),(143,110,58)]][(book+shelf)%4]
  model.box(x,x+width-1,y+2,y+height,-3,2,palette,book)
  model.box(x,x+width-1,y+3,y+3,-4,-4,m.BRONZE,book)
  x+=width+1
  if x>16:break
for y in range(4):
 model.box(-22+y*3,22-y*3,f+44+y,f+44+y,-5,5,m.OAK,25+y)
# The glass star/candles have their own emissive voxel mesh.
for x in (-19,19):
 model.box(x-1,x+1,f+48,f+52,-1,1,m.PAPER,3)
 model.put(x,f+53,0,(255,213,133),True)
 model.put(x,f+54,0,(255,243,210),True)
for x,y in [(0,40),(-1,39),(1,39),(-2,38),(0,38),(2,38),(-1,37),(1,37),(0,36)]:
 model.put(x,f+y,-5,(186,160,255),True)
frame=m.write('library',model)
frame.update(collision_center=[0,1.55,0],collision_size=[2.9,3.1,.65])
(out/'library.json').write_text(json.dumps(frame,indent=2)+'\n')
print(out)
