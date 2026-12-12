"""Paint the UVs and linear wear colours saved in the Blender sources.
Cut is measured in local stage units. Not a texture atlas. Contact RGBA
stores handling, flour, ink and material edge coverage per face corner.
"""
from math import atan2,cos,exp,pi,sin
def ramp(x,a,b):
    t=min(1,max(0,(x-a)/(b-a)))
    return t*t*(3-2*t)

def paint(name,mesh):
    mesh.uv_layers.new(name='Cut')
    mesh.color_attributes.new(name='Contact',type='FLOAT_COLOR',domain='CORNER')
    cut=mesh.uv_layers['Cut'].uv
    marks=mesh.color_attributes['Contact'].data
    geom=[(v.co.x,v.co.z,-v.co.y) for v in mesh.vertices]
    mats=[(m.name,int(m.get('finish',1))) for m in mesh.materials]
    axes=[(n.vector.x,n.vector.z,-n.vector.y) for n in mesh.corner_normals]
    for face in mesh.polygons:
        material,kind=mats[face.material_index]
        for index in face.loop_indices:
            x,y,z=geom[mesh.loops[index].vertex_index]
            nx,ny,nz=axes[index]
            u,v=x+.291*z,y+.17*z
            wear=pow(abs(nx*ny*nz)*5.196,.97)*.19
            meal=ink=edge=0.
            if name.startswith('Gauge'):
                # All six test casts use identical coordinates and contact area.
                u,v=x+.31*z,y+.07*z
                wear=max(wear,ramp(y,.197,.317)*ramp(y,.427,.367))
                edge=max(ramp(abs(x),.126,.151),ramp(y,.459,.486),ramp(y,.054,.033))
            elif name.endswith(('Palm','Tip','Phalanx','Proof','InkTip')):
                # The wood and scrape pattern follow the length of the finger.
                u,v=x+y*.66,z
                if name.endswith(('Tip','Proof','InkTip')):
                    wear=ramp(z,.011,.059)*ramp(y,.026,.012)
                    if name.startswith('Cook'): meal=wear*.57
                    if material=='printerDye' or name.endswith('InkTip'):
                        ink=max(ramp(z+.006*sin(x*171),.007,.046),ramp(z,.021,.031)*ramp(y,.016,.008))
                elif name.endswith('Phalanx'):
                    wear=ramp(abs(z-.031),.013,.028)
                    if name.startswith('Cook'): meal=.17+.57*wear
                else:
                    wear=.68*ramp(z,.08,.136)
                    if name.startswith('Cook'):
                        meal=wear*.86
                    if name=='BinderPalm':
                        ink=.82*ramp(z,.081,.129)*ramp(x,-.032,-.067)*ramp(y,-.019,.014)
            elif name.endswith('Fore'):
                u,v=x+.76*z,y+.081*sin(x*5+z*4)
                edge=max(ramp(y,.38,.437),ramp(y,.368,.344)*ramp(y,.289,.344))
                wear=edge*.78
                if name.startswith('Cook'):
                    meal=ramp(y+.024*cos(45*x+16*z)+.013*sin(52*z),.291,.423)*.98
                if name.startswith('Caller'): ink=ramp(y,.324,.448)*.34
            elif name.endswith('Upper'):
                u,v=x+.73*z,y+.17*x
                edge=ramp(y,.374,.551)
            elif name=='CookCoat':
                u,v=x+.34*z,y+.054*cos(12*x-.6*y)
                edge=ramp(abs(x),.35,.49)
                meal=exp(-((x+.228)**2/.022+(y-.693)**2/.029))*ramp(z,.373,.569)*.63
                wear=.62*meal
            elif name=='BinderCoat':
                u,v=x+.074*y+z*.27,y-.083*x
                ink=exp(-((x-.073)**2/.019+(y-.723)**2/.085))*ramp(z,.291,.409)*.67
            elif name.endswith(('Head','Mask')):
                # Different cuts at the brow, chin and cheeks show the carving.
                u,v=x+.224*z+.21*y*y,y+.107*z
                wear=max(wear,.63*ramp(z,.289,.441)*ramp(y,.146,-.04))
                edge=ramp(abs(x),.205,.361)*ramp(z,.086,.283)*.67
                if name=='CookHead':
                    meal=exp(-((x+.293)**2/.0035+(y+.094)**2/.0016))*ramp(z,.135,.284)*.48
                if name=='BinderHead':
                    ink=exp(-((x-.125)**2/.002+(y+.119)**2/.0023))*ramp(z,.171,.243)*.54
            elif name in ('Deckle','CarbonBlue','Slice','Writ'):
                u,v=x,z
                edge=max(ramp(abs(x),.112,.133),ramp(abs(z),.187,.212))
                wear=edge
            elif kind==2:
                u,v=x+y*.227,z+y*.591
                wear=max(wear,ramp(abs(ny),.542,.889)*.74)
            if material=='cakeDust': meal=1.
            if material=='printerDye': ink=.94
            cut[index].vector=(u,v)
            marks[index].color=(wear,meal,ink,edge)
