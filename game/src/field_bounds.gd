extends RefCounted
## Extend only the attacking side. Keep the objective and all original
## two-metre navigation cell IDs fixed, including on the German side.
const LOW=Vector2(-360.,-108.)
const HIGH=Vector2(144.,108.)
const SIZE=Vector2i(HIGH-LOW)
const GRID=Rect2i(Vector2i((LOW+HIGH)*.5),SIZE/2+Vector2i.ONE)

static func inside(p:Vector2)->bool:
	return p.x>=LOW.x and p.x<=HIGH.x and p.y>=LOW.y and p.y<=HIGH.y

static func edge(axis:int,delta:float)->float:
	return HIGH[axis] if delta>.0 else LOW[axis]
