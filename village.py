"""Village plan shared by the mesh, trim, ground, snow and collision exporter."""
from math import cos, sin
import numpy as np
from scipy.interpolate import PchipInterpolator

# x, z, width, depth, eave height, type, clockwise bearing in the XZ plane.
# The church sits up the bend. The houses by the fork follow the road,
# while the outlying barns turn onto their own farmyards.
HOMES = [
    (9, -14.4, 15, 8.5, 6.6, 2, -11),
    (-9, -12, 8, 7.5, 5.6, 0, 9),
    (-20.7, -10.9, 8.5, 6, 6.4, 0, -6),
    (-15, -24.8, 10, 5.4, 3.8, 1, 23),
    (25.1, -10.6, 8, 6, 4.7, 0, -21),
    (9.1, -28.4, 9, 6.4, 5.8, 0, -29),
    (23.3, -26.7, 8, 6, 3.8, 1, 64),
    (-29, 10, 9, 6, 4.4, 0, -8),
    (-15.5, 11.5, 9, 7, 5.4, 0, 11),
    (1.4, 12.5, 8, 7, 5.9, 0, -14),
    (14, 11.5, 7, 5, 4.8, 0, 14),
    (28.7, 10.1, 6.7, 7, 3.5, 1, -27),
    (-1.8, 27.9, 11, 6, 3.7, 1, 39),
    (-17.6, 26.6, 8.4, 5.5, 5, 0, -21),
]

# Detached barns mark the entrances to three farmyards.
YARDS = [
    (-49.6, -13.4, 8, 5.5, 3.9, 1, -18),
    (-43.5, 21.9, 7.1, 5.5, 3.7, 1, 38),
    (42.2, 13.8, 7.3, 5.2, 3.6, 1, 25),
]

def turn_faces(faces, start, x, z, angle):
    if not angle:
        return
    c, s = cos(angle), sin(angle)
    for i in range(start, len(faces)):
        faces[i] = tuple((x+c*(a-x)-s*(b-z), y, z+s*(a-x)+c*(b-z)) for a,y,b in faces[i])

def outline(x, z, w, d, angle):
    c, s = cos(angle), sin(angle)
    return [(x+c*a-s*b, z+s*a+c*b) for a,b in
            [(-w/2,-d/2), (w/2,-d/2), (w/2,d/2), (-w/2,d/2)]]

# Shape-preserving splines through the road centres keep the cart tracks
# continuous at bends. The two side streets meet the main road separately.
def curve(points):
    return PchipInterpolator(*zip(*points))

street = curve([(-224,3),(-154,-5),(-115,1),(-83,4),(-62,-.5),(-48,1.2),
                (-29,-.65),(-17,-1.65),(-8,0),(3,1.4),(13,.25),(25,-2.4),
                (40,.3),(53,-1.2),(72,2.1),(87,4),(135,-4),(224,3)])
north = curve([(-224,-63),(-108,-32),(-69,-21),(-44,-14),(-29,-7),
               (-21,-3.1),(-12,-1.6),(-6,-.65),(1,2),(224,45)])
south = curve([(-224,-40),(-5,6),(2,6.9),(10,8.2),(17,11.2),(26,16.7),
               (43,17.8),(61,13.6),(117,30),(224,66)])

def lanes(x, z):
    main=z-street(x).astype('f')
    cross=np.where(z<0, x-north(z).astype('f'), x-south(z).astype('f'))
    # Fade each branch out at its own junction, not across the square.
    cross=np.copysign(np.hypot(cross, np.maximum(0,1.3-np.abs(z))),cross)
    return main,cross

# Less worn drives break off the lanes and stop at the farm entrances.
# Distances to short swept segments are computed inside their bounds.
def drives(x, z):
    routes = [
        [(-56,0),(-51,-4),(-50,-10)], [(-42,1),(-44,7),(-42,13),(-42,19)],
        [(-6,-22),(-9,-21),(-14,-21)], [(8,8),(6,7),(1,8)],
        [(16,25),(9,28),(4,30),(1,29)], [(39,0),(42,5),(43,10)],
        [(25,-2),(25,-5),(23,-7)], [(-17,-1),(-18,3),(-16,7)],
        [(14,0),(15,4),(14,8)], [(-2,-12),(-2,-18),(2,-22),(7,-24)],
    ]
    d=np.full((z.size,x.size),8.,dtype='f')
    for path in routes:
        for (a,b),(c,e) in zip(path,path[1:]):
            i,j=x[0].searchsorted([min(a,c)-4,max(a,c)+4])
            k,l=z[:,0].searchsorted([min(b,e)-4,max(b,e)+4])
            dx,dz=c-a,e-b
            u,v=x[:,i:j]-a,z[k:l,:]-b
            t=np.clip((u*dx+v*dz)/(dx*dx+dz*dz),0.,1.)
            d[k:l,i:j]=np.minimum(d[k:l,i:j], np.hypot(u-dx*t,v-dz*t))
    return d
