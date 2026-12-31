"""Recreate profile adaptations. Input: Fotufilm Sources/FotufilmCore/Stocks."""
from pathlib import Path
import json, math, bisect, struct, sys
out=Path(__file__).resolve().parents[1]/'Resources'/'Stocks'
out.mkdir(exist_ok=True)
catalog=[]
def clamp(x): return max(0.,min(1.,x))
def interpolate(grid, values, v):
    pos=bisect.bisect_right(grid,v)
    if pos==0: return values[0]
    if pos==len(grid): return values[-1]
    f=(v-grid[pos-1])/(grid[pos]-grid[pos-1])
    return values[pos-1]*(1-f)+values[pos]*f
def transfer(curve,slide):
    if 'sampled' in curve:
        density=curve['sampled']['density']
        logs=curve['sampled']['logExposure']
        low,high=min(density),max(density)
        center=interpolate(density,logs,(high+low)*.5)
        span=interpolate(density,logs,low+(high-low)*.90)-interpolate(density,logs,low+(high-low)*.10)
        def fn(x):
            return (interpolate(logs,density,center+(x-.5)*max(span,0.1)*1.45)-low)/max(.001,high-low)
    else:
        gamma=curve['gamma']
        def fn(x):return 1/(1+math.exp(-(x-.5)*(4+2.5*gamma)))
    return [clamp(x*.65+fn(x)*.35) for x in (i/1024 for i in range(1025))]
for file in sorted(Path(sys.argv[1]).glob('*.json')):
    if file.stem.startswith('example'):continue
    a=json.loads(file.read_text()); key=a['id']; slide=a['isReversal']; mono=a['isMonochrome']
    category='黑白' if mono else '电影' if 'motion' in a['subtitle'] or 'cinestill' in key else '特殊' if key.startswith(('lomo','instax','infrared','aerochrome','phoenix')) else '正片' if slide else '负片'
    catalog.append(dict(id=key,name=a['name'],brand=a['subtitle'].split(' ·')[0],family=category,grain=round(a['grainStrength']*1650)))
    curves=[transfer(c,slide) for c in a['curves']]
    mat=a['sensitivity']
    brand=catalog[-1]['brand']
    tint={'Fujifilm':(-.023,.02,.008),'Kodak':(.035,.009,-.023),'Agfa':(.025,-.015,.006)}.get(brand,(.0,.0,.0))
    if key.startswith('portra'):tint=(.04,.002,-.012)
    if key in ['vision500t','cinestill800t']:tint=(-.03,.012,.055)
    chroma=1.19 if slide else 1.08
    if key.startswith(('portra','instax','pro400h')):chroma=.93
    if key.startswith(('velvia','ektar','gold','ultramax','phoenix')):chroma=1.34
    if key=='lomochromemetropolis':chroma=.48
    blend=1 if mono or key.startswith(('lomochrome','infrared','aerochrome')) else .54
    data=bytearray()
    for b in range(17):
        for g in range(17):
            for r in range(17):
                rgb=[r/16,g/16,b/16]
                v=[clamp((1-blend)*rgb[k]+blend*sum(i*j for i,j in zip(row,rgb))/max(.01,sum(row))) for k,row in enumerate(mat)]
                y=sum(i*j for i,j in zip(v,[.2126,.7152,.0722]))
                color=[curves[i][round(1024*clamp(y+(c-y)*chroma))] for i,c in enumerate(v)]
                if mono:color=[sum(color)/3]*3
                else:color=[clamp(c+tint[k]*(.4+2*c*(1-c))) for k,c in enumerate(color)]
                data+=struct.pack('<ffff',*color,1)
    (out/(key+'.rgba')).write_bytes(data)
assert len(catalog)==49
(out/'catalog.json').write_text(json.dumps(catalog,ensure_ascii=False,indent=2))
