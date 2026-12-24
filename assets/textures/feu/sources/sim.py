# Simulation 3D d'un feu -> planche de 64 images. python3 sim.py flamme|explosion|bouffee sortie
import sys,numpy as np,scipy.fft as F,time
from numba import njit,prange,set_num_threads
from PIL import Image
genre,sortie=sys.argv[1],sys.argv[2]; T=int(sys.argv[3]) if len(sys.argv)>3 else 2
graine=int(sys.argv[4]) if len(sys.argv)>4 else 1
set_num_threads(T); rng=np.random.default_rng(graine)
N=(96,96,144); f4=np.float32
@njit(parallel=True,fastmath=True)
def lire(q,X,Y,Z):
    a,b,c=q.shape; o=np.empty_like(q)
    for i in prange(a):
        for j in range(b):
            for k in range(c):
                x=X[i,j,k];y=Y[i,j,k];z=Z[i,j,k]
                z=min(max(z,0.),c-1.001)
                i0=int(np.floor(x));j0=int(np.floor(y));k0=int(z)
                u=x-i0;v=y-j0;w=z-k0
                i1=(i0+1)%a;j1=(j0+1)%b;i0%=a;j0%=b;k1=k0+1
                o[i,j,k]=((q[i0,j0,k0]*(1-u)+q[i1,j0,k0]*u)*(1-v)+(q[i0,j1,k0]*(1-u)+q[i1,j1,k0]*u)*v)*(1-w)+((q[i0,j0,k1]*(1-u)+q[i1,j0,k1]*u)*(1-v)+(q[i0,j1,k1]*(1-u)+q[i1,j1,k1]*u)*v)*w
    return o
I,J,K=np.meshgrid(*[np.arange(n,dtype=f4) for n in N],indexing='ij')
kx,ky,kz=np.meshgrid(F.fftfreq(N[0])*2*np.pi,F.fftfreq(N[1])*2*np.pi,F.rfftfreq(N[2])*2*np.pi,indexing='ij')
kx,ky,kz=[k.astype(f4) for k in(kx,ky,kz)]; k2=kx**2+ky**2+kz**2;k2[0,0,0]=1
def bruit(ech,anis=1):
    s=F.rfftn(rng.standard_normal(N).astype(f4),workers=T)*np.exp(-k2*ech*ech/2); b=F.irfftn(s,N,workers=T);return (b/b.std()).astype(f4)
def projeter(u):
    U=[F.rfftn(c,workers=T) for c in u]; d=(kx*U[0]+ky*U[1]+kz*U[2])/k2
    return U[0]-kx*d,U[1]-ky*d,U[2]-kz*d
def grad(q): return [np.gradient(q,axis=a).astype(f4) for a in range(3)]
def pas(u,champs,force,dt,conf,expansion=None):
    X,Y,Z=I-dt*u[0],J-dt*u[1],K-dt*u[2]
    u=[lire(c,X,Y,Z) for c in u]
    Xb,Yb,Zb=I+dt*u[0],J+dt*u[1],K+dt*u[2]
    out=[]
    for q in champs:
        a=lire(q,X,Y,Z); b=lire(a,Xb,Yb,Zb); c=a+.5*(q-b); out.append(np.clip(c,0,q.max()).astype(f4))
    for i in range(3):
        if force[i] is not None: u[i]=u[i]+dt*force[i]
    # tourbillons
    g=[grad(c) for c in u]
    w=[g[2][1]-g[1][2],g[0][2]-g[2][0],g[1][0]-g[0][1]]; m=np.sqrt(w[0]**2+w[1]**2+w[2]**2)
    n=grad(m); l=np.sqrt(n[0]**2+n[1]**2+n[2]**2)+1e-5; n=[c/l for c in n]
    u[0]+=dt*conf*(n[1]*w[2]-n[2]*w[1]);u[1]+=dt*conf*(n[2]*w[0]-n[0]*w[2]);u[2]+=dt*conf*(n[0]*w[1]-n[1]*w[0])
    ep=np.clip((K-N[2]+16)/16,0,1)+np.clip((3-K)/3,0,1); 
    for i in range(3): u[i]=(u[i]*(1-.6*ep)).astype(f4)
    if expansion is not None:   # gaz qui se dilate
        E_=F.rfftn(expansion,workers=T)/k2
        U=projeter(u); U=(U[0]-1j*kx*E_,U[1]-1j*ky*E_,U[2]-1j*kz*E_)
    else: U=projeter(u)
    return [F.irfftn(c,N,workers=T).astype(f4) for c in U],out
bord=lambda D:np.clip((46-abs(D-47.5))/10,0,1)
MB=(bord(I)*np.clip((N[2]-4-K)/22,0,1)*np.clip((K-(4 if genre=='flamme' else 12))/6,0,1)).astype(f4)
P0,P1=(.12,2.2) if genre=='flamme' else (.2,3.)
def rendre(Tm,S,ke,ks):
    S=S*MB; j=MB*ke*np.clip(Tm-P0,0,None)**P1; tau=ks*S
    av=np.cumsum(tau[:, ::-1],axis=1)-tau[:, ::-1]*.5; tr=np.exp(-av[:, ::-1])
    L=(j*tr).sum(1); Tc=(j*tr*Tm).sum(1)/(L+1e-5); op=1-np.exp(-tau.sum(1))
    # lumiere du dessus sur la fumee
    ombre=np.exp(-.35*(np.cumsum(tau[:,:,::-1],axis=2)[:,:,::-1])); cl=(ombre*tau*tr).sum(1)/((tau*tr).sum(1)+1e-4)
    return [a.T[::-1] for a in(L,Tc,op,cl)]
z0=lambda:np.zeros(N,f4)
u=[z0(),z0(),z0()];Tm,S,Fu=z0(),z0(),z0(); R=np.sqrt((I-47.5)**2+(J-47.5)**2)
im=[];t0=time.time()
if genre=='flamme':
    chauffe,img,sub,dt=105,64,1,1.0
    for n in range(chauffe+(img+16)*sub):
        if n%5==0: b=.55*(b if n else 0)+.83*bruit(6)[:,:,0:1]; b2=bruit(7)
        ph=n*.9
        src=np.clip(1.3-R/27,0,1)*np.clip(.55+.9*b,0,1.2)*np.exp(-((K-7)/2.5)**2)
        Fu=np.maximum(Fu,(src*(.75+.35*b)).clip(0,1.1).astype(f4))
        br=np.minimum(Fu,.085*dt); Fu=Fu-br
        Tm=Tm+br*3.2*(1-.55*Tm).clip(0,1); Tm=np.clip(Tm-dt*(.031+.05*Tm**3),0,1.6)
        S=np.clip(S+br*.5,0,None)*.965
        fx=.05*b2*(Tm>.05); fy=.05*np.roll(b2,31,1)*(Tm>.05)
        u,(Tm,S,Fu)=pas(u,[Tm,S,Fu],[fx,fy,.34*Tm],dt,.26)
        if n>=chauffe and (n-chauffe)%sub==0: im.append(rendre(Tm,S,.16,.05))
else:
    grand=genre=='explosion'
    b=bruit(5);b2=bruit(10);h=30 if grand else 24
    r=np.sqrt((I-47.5)**2+(J-47.5)**2+((K-h)*1.15)**2)
    Fu=np.clip((1.35-r/((14 if grand else 10)*(1+.16*b2+.16*b)))*2.6,0,2.4 if grand else 1.6).astype(f4)
    d=np.sqrt(r*r+1); vit=(2.6 if grand else 1.4)*np.clip(1.6-r/15,0,1)
    u=[((I-47.5)/d*vit*(1+.9*b)).astype(f4),((J-47.5)/d*vit*(1+.9*np.roll(b,40,0))).astype(f4),((K-h)/d*vit+.7*(vit>0)).astype(f4)]
    for n in range(64*2):
        dt=.8 if n>14 else 1.0
        if n%6==0: b2=bruit(6)
        br=np.minimum(Fu,(.11 if grand else .12)*dt); Fu=Fu-br
        Tm=np.clip(Tm+br*2.6,0,1.7); Tm=np.clip(Tm-dt*(1+.55*b2).clip(.25,2.6)*((.0075 if grand else .012)+.026*Tm**3),0,1.7)
        S=(S+br*1.0)*(.994 if n<70 else .982)
        exp=(br*(.95 if grand else .75)).astype(f4)
        a=(Tm+.4*S>.05)
        u,(Tm,S,Fu)=pas(u,[Tm,S,Fu],[.07*b2*a,.07*np.roll(b2,31,1)*a,.075*Tm+.012*S],dt,.35,exp)
        if n%2==0: im.append(rendre(Tm,S,.14,.11))
print(genre,'sim',round(time.time()-t0,1),'s max T',float(Tm.max()))
a=np.array(im,f4); np.savez_compressed(sortie,a=a)
