"""Generates every piece and the board frame as OBJ files (1 unit = 1 square)."""
import numpy as np, os
from scipy.ndimage import distance_transform_edt, gaussian_filter
from skimage.measure import marching_cubes
OUT=os.path.join(os.path.dirname(__file__),'..','models')

class Mesh:
    def __init__(s): s.v=[];s.n=[];s.f=[];s.c=0
    def add(s,v,n,f):
        v=np.asarray(v,float);n=np.asarray(n,float);f=np.asarray(f,int)
        # make winding agree with normals
        fn=np.cross(v[f[:,1]]-v[f[:,0]],v[f[:,2]]-v[f[:,0]])
        flip=(fn*n[f].sum(1)).sum(1)<0
        f=f.copy();f[flip]=f[flip][:,[0,2,1]]
        ok=np.linalg.norm(fn,axis=1)>1e-10
        s.v.append(v);s.n.append(n);s.f.append(f[ok]+s.c);s.c+=len(v)
    def save(s,name):
        v=np.vstack(s.v);n=np.vstack(s.n);f=np.vstack(s.f)+1
        with open(f'{OUT}/{name}.obj','w') as h:
            h.write(f'o {name}\n')
            h.writelines('v %.5f %.5f %.5f\n'%tuple(a) for a in v)
            h.writelines('vn %.4f %.4f %.4f\n'%tuple(a) for a in n)
            h.write('s 1\n')
            h.writelines('f %d//%d %d//%d %d//%d\n'%(a,a,b,b,c,c) for a,b,c in f)
        print(name,'verts',len(v),'tris',len(f),'height %.2f'%v[:,1].max(),'rad %.2f'%np.abs(v[:,0]).max())

def path(cmds):
    pts=[];cur=None
    for c in cmds:
        if len(c)==2: cur=np.array(c,float);pts.append(cur)
        else:
            q=np.array(c[:2],float);e=np.array(c[2:],float)
            for t in np.linspace(0,1,11)[1:]: pts.append((1-t)**2*cur+2*t*(1-t)*q+t*t*e)
            cur=e
    return np.array(pts)

def split_normals(p,crease=28):
    d=np.diff(p,axis=0);L=np.linalg.norm(d,axis=1);k=L>1e-7
    p=np.vstack([p[:-1][k],p[-1:]]);d=np.diff(p,axis=0);L=np.linalg.norm(d,axis=1);d/=L[:,None]
    n=np.stack([d[:,1],-d[:,0]],1)   # outward for a profile running upward
    A=[];B=[]
    for i in range(len(d)):
        a=b=n[i]
        if i>0 and n[i]@n[i-1]>np.cos(np.radians(crease)): a=n[i]*L[i-1]+n[i-1]*L[i]
        if i<len(d)-1 and n[i]@n[i+1]>np.cos(np.radians(crease)): b=n[i]*L[i+1]+n[i+1]*L[i]
        A.append(a/np.linalg.norm(a));B.append(b/np.linalg.norm(b))
    return p,A,B

def lathe(m,cmds,seg=72,center=(0,0)):
    p,A,B=split_normals(path(cmds))
    a=np.linspace(0,2*np.pi,seg+1);c,s=np.cos(a),np.sin(a)
    for i in range(len(p)-1):
        V=[];N=[]
        for q,n in((p[i],A[i]),(p[i+1],B[i])):
            V.append(np.stack([q[0]*c+center[0],np.full_like(c,q[1]),q[0]*s+center[1]],1))
            N.append(np.stack([n[0]*c,np.full_like(c,n[1]),n[0]*s],1))
        j=np.arange(seg);k=seg+1
        F=np.vstack([np.stack([j,j+1,j+k],1),np.stack([j+1,j+k+1,j+k],1)])
        m.add(np.vstack(V),np.vstack(N),F)

def ball(m,c,r,seg=20):
    t=np.linspace(-np.pi/2,np.pi/2,13)
    lathe(m,[(max(r*np.cos(x),0),c[1]+r*np.sin(x)) for x in t],seg,(c[0],c[2]))

def flat(m,quad):
    q=np.array(quad,float);n=np.cross(q[1]-q[0],q[2]-q[0]);n/=np.linalg.norm(n)
    m.add(q,np.tile(n,(4,1)),[[0,1,2],[0,2,3]])

def base(R,top):
    return [(0,0),(R-.02,0),(R,.02),(R,.085),(R,.125,R-.045,.13),(R-.06,.13),(R-.06,.15),
            (R-.02,.17,R-.045,.21),(R-.075,.235,R-.10,.24)]+top

def collar(r,y):   # two stacked beads
    return [(r-.03,y),(r+.045,y+.005,r+.045,y+.03),(r+.045,y+.055,r-.02,y+.06),(r+.015,y+.075,r-.03,y+.095)]

def volume(m,F,org,h):
    v,f,n,_=marching_cubes(F,0,spacing=(h,)*3)
    v=v+org
    g=np.stack(np.gradient(gaussian_filter(F,.8)),-1)
    from scipy.ndimage import map_coordinates
    idx=((v-org)/h).T
    n=-np.stack([map_coordinates(g[...,i],idx,order=1) for i in range(3)],1)
    n/=np.linalg.norm(n,axis=1)[:,None]+1e-9
    m.add(v,n,f)

# ---- pawn
m=Mesh()
lathe(m,base(.32,[(.13,.30,.10,.52)]+collar(.12,.52)+[(.085,.625)]))
ball(m,(0,.765,0),.165,48); m.save('pawn')
# ---- rook
m=Mesh()
lathe(m,base(.355,[(.20,.32,.175,.66)]+collar(.19,.66)+[(.17,.77),(.245,.80,.25,.84),(.25,.93),(.18,.93),(.18,.88),(0,.88)]))
for k in range(6):
    a=np.linspace(k*np.pi/3,k*np.pi/3+np.pi/3*.66,9)
    c,s=np.cos(a),np.sin(a);r0,r1,y0,y1=.18,.25,.92,1.02
    P=lambda r,y,i:(r*c[i],y,r*s[i])
    for i in range(8):
        for r,sg in((r1,1),(r0,-1)):
            v=[P(r,y0,i),P(r,y0,i+1),P(r,y1,i+1),P(r,y1,i)]
            n=[(sg*c[j],0,sg*s[j]) for j in(i,i+1,i+1,i)]
            m.add(v,n,[[0,1,2],[0,2,3]])
        m.add([P(r0,y1,i),P(r1,y1,i),P(r1,y1,i+1),P(r0,y1,i+1)],[(0,1,0)]*4,[[0,1,2],[0,2,3]])
    for i,sg in((0,1),(8,-1)):
        m.add([P(r0,y0,i),P(r1,y0,i),P(r1,y1,i),P(r0,y1,i)],[(sg*s[i],0,-sg*c[i])]*4,[[0,1,2],[0,2,3]])
m.save('rook')
# ---- bishop (mitre is a volume so the slit can be cut)
m=Mesh()
lathe(m,base(.34,[(.13,.34,.095,.76)]+collar(.12,.76)+[(.075,.87)]))
h=.0085;g=np.arange(-.21,.21,h);y=np.arange(.82,1.32,h)
X,Y,Z=np.meshgrid(g,y,g,indexing='ij')
yy=np.array([.83,.855,.90,.96,1.02,1.09,1.16,1.22,1.265,1.29]);rr=np.array([.06,.115,.155,.172,.168,.145,.108,.066,.03,0.])
from scipy.interpolate import PchipInterpolator
R=PchipInterpolator(yy,rr)(np.clip(Y,.83,1.29))
F=R-np.hypot(X,Z);F=np.minimum(F,(Y-.835)); F=np.where(Y>1.285,np.minimum(F,1.285-Y),F)
u=(X*np.cos(.62)-(Y-1.13)*-np.sin(.62));w=-X*np.sin(.62)+(Y-1.13)*np.cos(.62)
slit=np.maximum(np.abs(X*.80-(Y-1.10)*.60)-.017, .035-(X*.60+(Y-1.10)*.80)-.02)
F=np.minimum(F,slit); volume(m,gaussian_filter(F,.7),np.array([g[0],y[0],g[0]]),h)
ball(m,(0,1.31,0),.042,24); m.save('bishop')
# ---- queen
m=Mesh()
lathe(m,base(.375,[(.15,.40,.105,.98)]+collar(.135,.98)+[(.085,1.09),(.10,1.22,.20,1.36),(.205,1.385),(.175,1.385),(.13,1.35,.10,1.40),(.07,1.445,0,1.455)]))
for k in range(10):
    a=k*np.pi/5; ball(m,(.19*np.cos(a),1.40,.19*np.sin(a)),.036)
ball(m,(0,1.49,0),.058,28); m.save('queen')
# ---- king
m=Mesh()
lathe(m,base(.39,[(.16,.42,.115,1.08)]+collar(.145,1.08)+[(.09,1.19),(.12,1.30,.185,1.45),(.185,1.475),(.165,1.485),(.12,1.54,.05,1.56),(.035,1.585),(0,1.59)]))
def prism(poly,t,b):
    P=np.array(poly);c=P.mean(0);n=len(P);I=c+(P-c)*(1-b)
    for sg in(1,-1):
        cc=np.array([[c[0],c[1],sg*t]]);v=np.vstack([np.c_[I,np.full(n,sg*t)],cc])
        m.add(v,[(0,0,sg)]*(n+1),[[i,(i+1)%n,n] for i in range(n)])
        for i in range(n):
            j=(i+1)%n;q=np.array([[*P[i],sg*t*.55],[*P[j],sg*t*.55],[*I[j],sg*t],[*I[i],sg*t]])
            e=P[j]-P[i];nn=np.array([e[1],-e[0],0]);nn/=np.linalg.norm(nn)
            if nn[:2]@((P[i]+P[j])/2-c)<0:nn=-nn
            nn=nn+[0,0,sg];nn/=np.linalg.norm(nn);m.add(q,[nn]*4,[[0,1,2],[0,2,3]])
    for i in range(n):
        j=(i+1)%n;e=P[j]-P[i];nn=np.array([e[1],-e[0],0]);nn/=np.linalg.norm(nn)
        if nn[:2]@((P[i]+P[j])/2-c)<0:nn=-nn
        m.add([[*P[i],-t*.55],[*P[j],-t*.55],[*P[j],t*.55],[*P[i],t*.55]],[nn]*4,[[0,1,2],[0,2,3]])
cy=1.70
for a in range(4):
    c,s=[1,0,-1,0][a],[0,1,0,-1][a]; L=.125 if a==3 else .10
    prism([(x*c-y_*s,cy+x*s+y_*c) for x,y_ in[(-.01,-.022),(L,-.055),(L,.055),(-.01,.022)]],.034,.12)
m.save('king')
# ---- knight: a carved relief, inflated from a side silhouette
m=Mesh()
lathe(m,base(.355,[(.262,.262),(.255,.285),(0,.285)]))
def spline(P,k=14):
    P=np.array(P,float);n=len(P);o=[]
    for i in range(n):
        a,b,c,d=P[i-1],P[i],P[(i+1)%n],P[(i+2)%n]
        for t in np.linspace(0,1,k,endpoint=False):
            o.append(.5*(2*b+(c-a)*t+(2*a-5*b+4*c-d)*t*t+(3*b-a-3*c+d)*t**3))
    return np.array(o)
from skimage.draw import polygon2mask
h=.009;gx=np.arange(-.38,.48,h);gy=np.arange(.22,1.36,h);gz=np.arange(-.30,.30,h)
def sdf(P):
    s=3;mk=polygon2mask((len(gx)*s,len(gy)*s),(P-[gx[0],gy[0]])/h*s)
    d=(distance_transform_edt(mk)-distance_transform_edt(~mk))*h/s
    return gaussian_filter(d,1.5)[s//2::s,s//2::s]
sil=spline([(.235,.24),(.262,.36),(.245,.50),(.175,.62),(.125,.70),(.150,.755),(.235,.735),(.315,.690),(.375,.690),(.402,.735),(.408,.79),(.385,.85),(.320,.925),(.250,1.01),(.185,1.10),(.105,1.165),(0,1.165),(-.11,1.115),(-.205,1.00),(-.262,.84),(-.285,.66),(-.280,.46),(-.255,.24)])
X,Y=np.meshgrid(gx,gy,indexing='ij')
d=sdf(sil)
T=np.interp(Y,[.24,.40,.60,.80,1.0,1.17],[.245,.225,.185,.155,.135,.10])
T=T*np.interp(X-.0*Y,[.12,.40],[1,.70])
u=np.clip(d/.15,-1,1)
H=T*np.sqrt(np.clip(1-(1-np.clip(u,0,1))**2,0,1))
bump=lambda x,y,r,a:a*np.exp(-((X-x)**2+(Y-y)**2)/(2*r*r))
H+=bump(.115,.84,.075,.032)                    # cheek
H+=bump(.205,1.00,.040,.030)-bump(.222,.975,.024,.040) # brow and eye
H+=bump(.222,.973,.013,.034)
H-=bump(.372,.800,.015,.034)                   # nostril
H+=bump(.352,.815,.026,.012)
def seg(ax,ay,bx,by,w,a):
    t=np.clip(((X-ax)*(bx-ax)+(Y-ay)*(by-ay))/((bx-ax)**2+(by-ay)**2),0,1)
    return a*np.exp(-((X-ax-t*(bx-ax))**2+(Y-ay-t*(by-ay))**2)/(2*w*w))
H-=seg(.41,.745,.285,.775,.009,.036)           # mouth
# mane: raised locks along the back of the neck
back=(d<.135)&(X<.09-.30*np.clip(.95-Y,0,1))
mask=gaussian_filter(back.astype(float),1.2)
ang=np.arctan2(Y-.62,X-.12)
lock=np.abs(np.sin(ang*9.5+d*13))
H+=mask*(.030*lock**.6-.004)*np.clip(d/.03,0,1)
H=np.where(d>0,np.maximum(H,.012*np.clip(d/.02,0,1)),0)
Gm=np.where(d>0,H*H,d*.06)
Zg=gz[None,None,:]
F=Gm[:,:,None]-Zg**2
F=np.sign(F)*np.sqrt(np.abs(F))*.5
ear=sdf(spline([(.035,1.12),(.02,1.17),(.045,1.235),(.105,1.315),(.135,1.25),(.150,1.17),(.14,1.10),(.09,1.08)]))
E=np.minimum(ear[:,:,None]*1.0,.034-np.abs(np.abs(Zg)-(.066+.10*np.clip(Y-1.12,0,1))[:,:,None]))
inner=bump(.098,1.205,.022,.022)[:,:,None]*(np.abs(Zg)>.07)
F=np.maximum(F,E-inner)
F=np.minimum(F,(Y-.262)[:,:,None])
volume(m,gaussian_filter(F,.9),np.array([gx[0],gy[0],gz[0]]),h); m.save('knight')
# ---- board frame: a moulding swept round a square
m=Mesh()
p,A,B=split_normals(path([(4.0,-.05),(4.0,.012),(4.02,.035),(4.05,.04),(4.50,.04),(4.58,.04,4.585,-.03),(4.585,-.20),(4.60,-.215),(4.66,-.23,4.68,-.33),(4.68,-.45)]))
for k in range(4):
    c,s=np.cos(k*np.pi/2),np.sin(k*np.pi/2)
    rot=lambda x,z:(x*c-z*s,x*s+z*c)
    for i in range(len(p)-1):
        V=[];N=[]
        for q,n in((p[i],-A[i]),(p[i+1],-B[i])):
            for z in(-q[0],q[0]):
                a,b=rot(q[0],z);V.append((a,q[1],b));a,b=rot(n[0],0);N.append((a,n[1],b))
        m.add(V,N,[[0,1,3],[0,3,2]])
m.save('frame')
