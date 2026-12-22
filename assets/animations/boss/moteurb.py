"""Moteur d'animation du Chevalier du Neant (numpy), derive de moteur.py.
En plus : la lame se donne par sa direction (canal lame), les poignets se placent seuls, et la main gauche
peut tenir le manche (canal prise, 0 a 1). Repere glTF : +Y haut, +Z devant, +X sa gauche.
Les cles decrivent bassin, dos, tete, mains, pieds ; bras et jambes sont calcules (IK)."""
import json, os, struct, numpy as np
from math import radians as rad
G=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','..','') # la racine du jeu
def charger(f):
    d=open(f,'rb').read(); n=struct.unpack('<I',d[12:16])[0]
    return json.loads(d[20:20+n]), d[20+n+8:]
CT={5120:np.int8,5121:np.uint8,5122:np.int16,5123:np.uint16,5125:np.uint32,5126:np.float32}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def acc(j,b,i):
    a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; n=NC[a['type']]; t=CT[a['componentType']]
    o=v.get('byteOffset',0)+a.get('byteOffset',0); st=v.get('byteStride',0); s=np.dtype(t).itemsize*n
    if st and st!=s:
        r=np.frombuffer(b,np.uint8,offset=o,count=st*(a['count']-1)+s); r=np.lib.stride_tricks.as_strided(r,(a['count'],s),(st,1)).copy()
        return r.view(t).reshape(-1,n)
    return np.frombuffer(b,t,offset=o,count=a['count']*n).reshape(-1,n)
# --- quaternions (x,y,z,w)
def qm(q):
    x,y,z,w=np.asarray(q,float)/np.linalg.norm(q)
    return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
def mq(m):
    t=np.trace(m)
    if t>0: s=np.sqrt(t+1)*2; q=[(m[2,1]-m[1,2])/s,(m[0,2]-m[2,0])/s,(m[1,0]-m[0,1])/s,s/4]
    else:
        i=int(np.argmax(np.diag(m))); j=(i+1)%3; k=(i+2)%3
        s=np.sqrt(max(1e-12,1+m[i,i]-m[j,j]-m[k,k]))*2; q=[0]*4; q[i]=s/4; q[j]=(m[j,i]+m[i,j])/s; q[k]=(m[k,i]+m[i,k])/s; q[3]=(m[k,j]-m[j,k])/s
    return np.array(q)/np.linalg.norm(q)
def axe(a,d):
    a=np.asarray(a,float); a=a/np.linalg.norm(a); s=np.sin(rad(d)/2); return qm([*(a*s),np.cos(rad(d)/2)])
def E(e):
    """(penche en avant, tourne a gauche, penche a droite) en degres."""
    return axe((0,1,0),e[1])@axe((1,0,0),e[0])@axe((0,0,1),e[2])
def n(v): v=np.asarray(v,float); return v/max(1e-9,np.linalg.norm(v))
def repere(a,b):
    """matrice dont la 1re colonne est a, la 2e proche de b."""
    a=n(a); c=n(np.cross(a,b)); return np.stack([a,np.cross(c,a),c],1)
def angvec(m):
    q=mq(m); q=q if q[3]>=0 else -q; a=2*np.arccos(min(1,q[3])); return n(q[:3])*a if a>1e-6 else np.zeros(3)
def slerpm(a,b,u): 
    v=angvec(b@a.T)*u; t=np.linalg.norm(v); return (axe(v,np.degrees(t)) if t>1e-7 else np.eye(3))@a
# --- squelette
J,B=charger(G+'assets/modeles/monstres/chevalier_neant.glb'); NN=[x['name'] for x in J['nodes']]; ID={k:i for i,k in enumerate(NN)}
PAR=[-1]*len(NN)
for i,x in enumerate(J['nodes']):
    for c in x.get('children',[]): PAR[c]=i
ORD=[];
def _o(i): ORD.append(i); [_o(c) for c in J['nodes'][i].get('children',[])]
_o(J['scenes'][0]['nodes'][0])
R0=[qm(x.get('rotation',[0,0,0,1])) for x in J['nodes']]; T0=[np.array(x.get('translation',[0,0,0]),float) for x in J['nodes']]
def fk(R,T):
    GR=[None]*len(NN); GT=[None]*len(NN)
    for i in ORD:
        p=PAR[i]
        if p<0: GR[i],GT[i]=R[i],T[i]
        else: GR[i]=GR[p]@R[i]; GT[i]=GT[p]+GR[p]@T[i]
    return GR,GT
G0R,G0T=fk(R0,T0)
b=lambda s:ID['DEF-'+s]
HI,S1,S2,S3,NE,HE=b('hips'),b('spine.001'),b('spine.002'),b('spine.003'),b('neck'),b('head')
CO={'G':'.L','D':'.R'}
def os_(s,c): return b(s+CO[c])
class Pack:
    """Un pack d'animations du jeu, lu a un instant quelconque (meme squelette)."""
    def __init__(s,f):
        s.j,s.b=charger(f); s.a={x['name']:x for x in s.j['animations']}; s.c={}
    def lire(s,nom):
        if nom in s.c: return s.c[nom]
        x=s.a[nom]; r=[]
        for ch in x['channels']:
            sa=x['samplers'][ch['sampler']]; k=s.j['nodes'][ch['target']['node']]['name']
            if k in ID: r.append((ID[k],ch['target']['path'],acc(s.j,s.b,sa['input'])[:,0].astype(float),acc(s.j,s.b,sa['output']).astype(float)))
        s.c[nom]=(r,max(z[2][-1] for z in r)); return s.c[nom]
    def pose(s,nom,t,boucle=True):
        r,d=s.lire(nom); t=t%d if boucle else min(t,d); R=list(R0); T=list(T0)
        for i,p,ti,v in r:
            k=min(max(np.searchsorted(ti,t)-1,0),max(0,len(ti)-2)); u=0 if len(ti)<2 else np.clip((t-ti[k])/(ti[k+1]-ti[k]),0,1)
            x=v[k]; y=v[min(k+1,len(v)-1)]
            if p=='rotation': y=y if x@y>=0 else -y; R[i]=qm(x+(y-x)*u)
            elif p=='translation': T[i]=x+(y-x)*u
        return R,T
# --- maille allegee, pour savoir ce qui touche le sol
def _maille():
    P=[];JJ=[];W=[]; jn=J['skins'][0]['joints']
    for m in J['meshes']:
        for p in m['primitives']:
            a=p['attributes']; v=acc(J,B,a['POSITION']); st=max(1,len(v)//2500)
            w=acc(J,B,a['WEIGHTS_0'])[::st].astype(float); w=w/w.sum(1,keepdims=True); P.append(v[::st]); JJ.append(np.array(jn)[acc(J,B,a['JOINTS_0'])[::st]]); W.append(w)
    P,JJ,W=map(np.concatenate,(P,JJ,W)); cape=np.array([x.startswith(('Cape','Pagne')) for x in NN])
    k=(cape[JJ]*W).sum(1)<.01; P,JJ,W=P[k],JJ[k],W[k]; return P,JJ,W,JJ[np.arange(len(JJ)),W.argmax(1)]
MP,MJ,MW,MD=_maille()
def peau(GR,GT):
    GR=np.array([x if x is not None else np.eye(3) for x in GR]); GT=np.array([x if x is not None else np.zeros(3) for x in GT])
    A=GR@np.transpose(np.array(G0R),(0,2,1)); Tt=GT-np.einsum('nij,nj->ni',A,np.array(G0T))
    v=np.einsum('vkij,vj->vki',A[MJ],MP)+Tt[MJ]; return (v*MW[...,None]).sum(1)
TRONC={i for i,x in enumerate(NN) if any(s in x for s in('hips','spine','neck','head','shoulder'))}
ESTTRONC=np.array([d in TRONC for d in MD])
LAMEP=(MD==os_('hand','D'))&(np.linalg.norm(MP-G0T[os_('hand','D')],axis=1)>.25)
def plancher(y,m,k=.05): # max(y,m) en douceur
    return y if (y-m)/k>35 else m+k*np.log1p(np.exp(max((y-m)/k,-40)))
EPEE_O=np.array([-.016,.091,0.]); # poignee, dans le repere de l'os de la main droite (l'axe de la lame est +Z)
POIGNE=.17 # la main gauche tient le manche a cette distance derriere la droite
def epee(GR,GT):
    h=os_('hand','D'); o=GT[h]+GR[h]@EPEE_O; l=GR[h][:,2]; return o-l*.32,o+l*1.69
PIED_L=np.array([-.016,.091,-.322]); POINTE_L=np.array([-.016,.091,1.694])
def proches(a,b,c,d):
    """les points les plus proches de deux segments."""
    u,v,w=b-a,d-c,a-c; A,B_,C,D_,E_=u@u,u@v,v@v,u@w,v@w; de=A*C-B_*B_
    s_=np.clip((B_*E_-C*D_)/de,0,1) if de>1e-9 else 0.
    t_=np.clip((B_*s_+E_)/C,0,1) if C>1e-9 else 0.
    s_=np.clip((B_*t_-D_)/A,0,1); return a+u*s_,c+v*t_
# le corps en capsules, comme le jeu (scripts/combat/corps/chevalier_neant_50.corps) : os, bas, haut, rayon
CAPS=[(HI,(0,-.0812,.0377),(0,-.0286,.0377),.168),(S1,(0,.0454,.0346),(0,.0455,.0346),.130),(S2,(0,.0249,.0656),(0,.025,.0656),.139),(S3,(-.003,.1254,-.0232),(-.003,.1255,-.0232),.198),
  (NE,(0,.095,0),(0,.0951,0),.09),(HE,(0,.172,-.003),(0,.276,-.003),.107),(os_('thigh','G'),(.02,.115,-.0236),(.02,.318,-.0236),.089),(os_('thigh','D'),(-.02,.115,-.0236),(-.02,.318,-.0236),.089),
  (os_('shin','G'),(.015,.004,-.0128),(.015,.3436,-.0128),.068),(os_('shin','D'),(-.015,.004,-.0128),(-.015,.3436,-.0128),.068)]
CAPS=[(o,np.array(a,float),np.array(b_,float),r) for o,a,b_,r in CAPS]
# --- interpolation
def pchip(t,X,x):
    t=np.asarray(t,float); X=np.asarray(X,float)
    if X.ndim==1: X=X[:,None]; sq=True
    else: sq=False
    N=len(t)
    if N==1 or x<=t[0]: r=X[0]
    elif x>=t[-1]: r=X[-1]
    else:
        k=np.searchsorted(t,x,side='right')-1; h=np.diff(t)[:,None]; d=np.diff(X,axis=0)/h
        def pente(i):
            if i==0 or i==N-1: return np.zeros(X.shape[1])
            a,b_=d[i-1],d[i]; w1=2*h[i]+h[i-1]; w2=h[i]+2*h[i-1]
            with np.errstate(all='ignore'): m=(w1+w2)/(w1/a+w2/b_)
            return np.where(a*b_>0,m,0.)
        u=(x-t[k])/h[k,0]; m0,m1=pente(k),pente(k+1); H=h[k,0]
        r=(2*u**3-3*u*u+1)*X[k]+(u**3-2*u*u+u)*H*m0+(3*u*u-2*u**3)*X[k+1]+(u**3-u*u)*H*m1
    return r[0] if sq else r
def scal(cles,x): return pchip([c[0] for c in cles],[c[1] for c in cles],x)
def rotk(t,M,x):
    Q=[mq(m) for m in M]
    for i in range(1,len(Q)):
        if Q[i]@Q[i-1]<0: Q[i]=-Q[i]
    return qm(pchip(t,Q,x))
# --- mains : doigts vers f, paume vers p
_R0D=None
def main_or(cote,f,p):
    s=1 if cote=='G' else -1; r0=repere((s,0,0),(0,-1,0)); return repere(f,p)@r0.T@G0R[os_('hand',cote)]
def main_epee(lame,f):
    """main droite : lame = direction de la lame, f = direction des doigts (vers l'avant du poing)."""
    r0=repere((0,0,1),(-1,0,0)); return repere(lame,f)@r0.T@G0R[os_('hand','D')]
EPEE_G=np.array([.016,.091,0.])
_z=G0R[os_('hand','D')][:,2]; _y=G0R[os_('hand','D')][:,1]
R0G=repere(np.array([-_z[0],_z[1],_z[2]]),np.array([-_y[0],_y[1],_y[2]])) # miroir de la main droite
def ik(S,W,pole,l1,l2):
    d=W-S; L=np.linalg.norm(d); Lm=(l1+l2)*.9985
    if L>Lm: W=S+d/L*Lm; L=Lm
    L=max(L,abs(l1-l2)+.02); u=n(d); x=(l1*l1-l2*l2+L*L)/(2*L); h=np.sqrt(max(0,l1*l1-x*x)); p=n(pole-u*(pole@u)); return S+u*x+p*h,W
def cadre(d,nrm): return np.stack([d,np.cross(nrm,d),nrm],1)
def humain(C,S_,W,El,HR,CF):
    """les angles d'un bras, comme chez un homme : 0 = poignee de main. (torsion de l'avant-bras, + paume vers le haut ;
    ecart du poignet, + vers le pouce ; flexion, + vers la paume ; direction du bras (dehors, haut, avant) ; rotation de l'epaule, + vers le corps)"""
    sg=1 if C=='D' else -1; a=n(W-El); u=S_-El; u=n(u-a*(u@a)); nr=np.cross(a,u); f=HR[:,1]; po=HR[:,2]
    M=np.stack([f,po,np.cross(f,po)],1); q=mq(M@np.stack([a,u,nr],1).T); tw=2*np.arctan2(q[:3]@a,q[3]); tw=(tw+np.pi)%(2*np.pi)-np.pi
    k,s_=np.cos(tw),np.sin(tw); u2=u*k+nr*s_; n2=-u*s_+nr*k
    dev=np.degrees(np.arcsin(np.clip(f@u2,-1,1))); fl=np.degrees(np.arctan2(f@n2,f@a))*sg
    e=CF.T@n(El-S_); m=CF.T@a; m=m-e*(m@e); h=np.array([0,-1.,0]); v=np.cross(h,e); w=1+h@e # du bras qui pend au bras en place, par le plus court chemin
    z=np.array([0,0,1.]); z0=z+np.cross(v,z)+np.cross(v,np.cross(v,z))/max(w,.05); z0=n(z0-e*(z0@e))
    ro=np.degrees(np.arctan2(np.cross(z0,m)@e,z0@m))*-sg if np.linalg.norm(m)>1e-3 else 0.
    return np.degrees(tw)*sg,dev,fl,e*np.array([-sg,1,1]),ro
def gene(C,S_,W,El,HR,CF,caps):
    """ce que ce bras a d'impossible pour un homme (0 : a l'aise)."""
    tw,dev,fl,e,ro=humain(C,S_,W,El,HR,CF); p=lambda x,a,b_,k:(max(0,a-x,x-b_)/k)**2
    c=p(tw,-85 if C=='G' else -60,80,14)+.35*(tw/90)**2+p(dev,-38,22,12)+p(fl,-60,60,14)+.2*(fl/60)**2+p(ro,-75,85,18)+.15*(ro/90)**2
    c+=(max(0,-e[2]-np.interp(e[1],[-1,-.5,0,.5,1],[.45,.82,.5,.2,0]))/.12)**2+(max(0,-e[0]-np.interp(e[2],[-1,0,.6,1],[0,.05,.6,.7]))/.12)**2+(max(0,e[1]-.25)/.5)**2
    for a_,b_,r in caps:
        _,q=proches(El,El+1e-4,a_,b_); c+=(max(0,r+.05-np.linalg.norm(El-q))/.03)**2
    return c
def coudes_humains(g,boucle,K=60):
    """tourne chaque coude autour de l'axe epaule-poignet, image par image, la ou un homme le mettrait. Les mains et la lame ne bougent pas."""
    N=len(g.t); r={}; cad=[]
    for t in g.t: g.calc(t); cad.append(dict(g.bras_))
    A=np.arange(K)*2*np.pi/K
    for C in 'DG':
        X=np.zeros((N,K)); L=[]
        for i in range(N):
            S_,W,po,l1,l2,CF,caps,main=cad[i][C]; d=n(W-S_); x=CF@np.array([0,-1.,0]) # repere du cercle du coude, lie a la poitrine
            if i: x=x0 # le meme repere, transporte d'une image a l'autre sans tourner sur lui-meme
            elif abs(d@x)>.9: x=CF@np.array([0,0,-1.])
            x=n(x-d*(d@x)); x0=x; y=np.cross(d,x); L.append((x,y))
            v=np.arctan2(po@y,po@x)
            for k,a in enumerate(A):
                p_=x*np.cos(a)+y*np.sin(a); El,W2=ik(S_,W,p_,l1,l2); e=(a-v+np.pi)%(2*np.pi)-np.pi
                X[i,k]=gene(C,S_,W2,El,main(El,W2),CF,caps)+.25*(e/1.2)**2
        # le plus court chemin d'une image a l'autre ; aux deux bouts, la meilleure place de la pose seule (les gestes s'enchainent)
        q=(np.arange(K)[:,None]-np.arange(K)[None])%K; q=np.minimum(q,K-q)*360/K; saut=(q/9.)**2*.12
        Y=X[0]*0+1e6; Y[X[0].argmin()]=0; B_=[]
        for i in range(1,N): Z=Y[:,None]+saut; k=Z.argmin(0); B_.append(k); Y=Z.min(0)+X[i]
        k=int(X[-1].argmin()); ch=[k]
        for b_ in B_[::-1]: k=int(b_[k]); ch.append(k)
        ch=np.unwrap(A[ch[::-1]]); G_=np.exp(-.5*(np.arange(-6,7)/2.2)**2); G_/=G_.sum()
        P_=np.pad(ch,6,mode='edge'); 
        if boucle: P_[:6]=ch[-7:-1]-ch[-1]+ch[0]; P_[-6:]=ch[1:7]-ch[0]+ch[-1]
        else: P_[:6]=2*ch[0]-ch[6:0:-1]; P_[-6:]=2*ch[-1]-ch[-2:-8:-1]
        ch=np.convolve(P_,G_,'valid'); r[C]=np.array([x*np.cos(a)+y*np.sin(a) for a,(x,y) in zip(ch,L)])
    g.coude=r
class Geste:
    """base(t) -> (R,T) ; canaux = dict de listes de cles."""
    def __init__(s,nom,duree,base,**c): s.nom,s.duree,s.base,s.c=nom,duree,base,c; s.coude=None; s.bras_={}
    def D(s,t): return np.asarray(scal(s.c['D'],t)) if 'D' in s.c else np.zeros(3)
    def calc(s,t,dh=0.):
        c=s.c; Rb,Tb=s.base(t); GRb,GTb=fk(Rb,Tb); R=list(Rb); T=list(Tb); D=s.D(t)
        z=lambda k,ret=0.: np.asarray(scal(c[k],t-ret)) if k in c else np.zeros(3)
        BFb=GRb[HI]@G0R[HI].T; hb=GTb[HI]
        # bassin
        pb=scal(c['pb'],t) if 'pb' in c else 1. # part de la pose de base dans les rotations
        k=lambda M:slerpm(np.eye(3),M,pb)
        hp=np.asarray(scal([(a,hb if v is None else (np.asarray(v[1])-D if v[0]=='w' else hb+np.asarray(v))) for a,v in c['bassin']],t)) if 'bassin' in c else hb
        hp=hp+np.array([0,dh,0]); BF=E(z('hrot'))@k(BFb); GR={},{}
        gR={HI:BF@G0R[HI]}; gT={HI:hp}
        pr=[None]*3
        for i,o in enumerate((S1,S2,S3)):
            Sb=BFb.T@GRb[o]@G0R[o].T; e=z('dos',.012*i)*(i+1)/3; gR[o]=BF@E(e)@k(Sb)@G0R[o]
            p=PAR[o]; gT[o]=gT[p]+gR[p]@Tb[o]
        CF=gR[S3]@G0R[S3].T; CFb=GRb[S3]@G0R[S3].T
        te=z('tete',.02)
        for o,f in((NE,.4),(HE,1.)):
            gR[o]=CF@E(te*f)@k(CFb.T@GRb[o]@G0R[o].T)@G0R[o]
            if 'regard' in c: # la tete reste tournee vers l'ennemi (devant), sans se devisser
                rg=float(scal(c['regard'],t))*(.45 if o==NE else 1.); q=CF.T@E(te); v=angvec(q); a_=np.linalg.norm(v); v=v*min(1,rad(68)/max(a_,1e-6)); q=CF@(axe(v,np.degrees(np.linalg.norm(v))) if a_>1e-6 else np.eye(3))
                gR[o]=slerpm(gR[o],q@G0R[o],rg)
            p=PAR[o]; gT[o]=gT[p]+gR[p]@Tb[o]
        def esp(sp): return {'w':(np.eye(3),-D),'h':(BF,gT[HI]),'c':(CF,gT[S3]),'t':(gR[HE]@G0R[HE].T,gT[HE])}[sp]
        def pt(cl,defaut):
            r=[]
            for a,v in cl:
                if v is None: r.append((a,defaut))
                else: q,o=esp(v[0]); r.append((a,o+q@np.asarray(v[1],float)))
            return np.asarray(scal(r,t))
        def ori(cl,defaut):
            r=[]
            for a,v in cl: r.append(defaut if v is None else esp(v[0])[0]@v[1])
            return rotk([a for a,_ in cl],r,t)
        def direc(cl,defaut):
            r=[]
            for a,v in cl: r.append((a,defaut if v is None else esp(v[0])[0]@n(v[1])))
            return n(scal(r,t))
        def poing(C,lame,W,S_):
            """oriente la main pour que la lame parte vers `lame`, doigts dans le prolongement du bras."""
            d=n(W-S_); d=d-lame*(d@lame); h=CF@np.array([.25 if C=='D' else -.25,-.6,.35]); h=h-lame*(h@lame)
            f=n(d+h*max(0.,.55-np.linalg.norm(d))*1.6)
            if C=='D': return main_epee(lame,f)
            return repere(lame,f)@R0G.T@G0R[os_('hand','G')]
        def bras(S_,E_,W_,prev):
            nr=np.cross(E_-S_,W_-E_); return n(nr) if np.linalg.norm(nr)>1e-4 else prev
        for C in 'GD':
            th,sh,fo,to=(os_(x,C) for x in('thigh','shin','foot','toe'))
            gT[th]=gT[HI]+gR[HI]@Tb[th]; A=np.array(pt(c['pied'+C],GTb[fo]) if 'pied'+C in c else GTb[fo])
            if 'sol' in c: A[1]=plancher(A[1],.085,.012)
            fe=z('prot'+C); sph=scal(c['pesp'],t) if 'pesp' in c else 0. # 0 : pied oriente dans le monde ; 1 : dans le bassin
            FR=slerpm(E(fe)@GRb[fo],BF@E(fe)@BFb.T@GRb[fo],sph)
            l1,l2=np.linalg.norm(Tb[sh]),np.linalg.norm(Tb[fo])
            kb=GTb[sh]-GTb[th]; ab=GTb[fo]-GTb[th]; kp=n(kb-n(ab)*(kb@n(ab)))
            gp=BF@BFb.T@kp; fp=E((0,fe[1],0))@kp; gp=n(gp*.5+fp*.5) if sph<.5 else gp
            if 'genou'+C in c: gp=n(gp+E((0,fe[1]*.8,0))@z('genou'+C)*4)
            Kn,A=ik(gT[th],A,gp,l1,l2); nb=bras(GTb[th],GTb[sh],GTb[fo],np.array([1.,0,0])); nm=bras(gT[th],Kn,A,np.array([1.,0,0]))
            for o,p0,p1,q0,q1 in((th,GTb[th],GTb[sh],gT[th],Kn),(sh,GTb[sh],GTb[fo],Kn,A)): gR[o]=cadre(n(q1-q0),nm)@cadre(n(p1-p0),nb).T@GRb[o]
            gT[sh]=Kn; gT[fo]=A; gR[fo]=FR; gR[to]=FR@axe((1,0,0),-float(scal(c['orteil'+C],t)) if 'orteil'+C in c else 0)@R[to]
        for C in 'DG':
            sg=1 if C=='G' else -1
            cl,ua,fa,ha=(os_(x,C) for x in('shoulder','upper_arm','forearm','hand'))
            gR[cl]=CF@E(z('clav'+C)*np.array([1,sg,sg]))@k(CFb.T@GRb[cl]@G0R[cl].T)@G0R[cl]; gT[cl]=gT[S3]+gR[S3]@Tb[cl]; gT[ua]=gT[cl]+gR[cl]@Tb[ua]
            wd=gT[S3]+CF@CFb.T@(GTb[ha]-GTb[S3]); hd=CF@CFb.T@GRb[ha]
            W=pt(c['main'+C],wd) if 'main'+C in c else wd
            l1,l2=np.linalg.norm(Tb[fa]),np.linalg.norm(Tb[ha])
            if C=='D':
                la=direc(c['lame'],GRb[ha][:,2]); W=np.array(W); u=n(W-gT[ua]); L=np.linalg.norm(W-gT[ua]); W=gT[ua]+u*min(L,(l1+l2)*.985)
                if 'libre' not in c: # la pointe ne passe pas sous le sol
                    W[1]=plancher(W[1],.12,.03); mn=(.0-W[1])/1.69; e=plancher(la[1],mn,.02)
                    if e>la[1]+1e-4 and e<.98: q=n(np.array([la[0],0,la[2]])); la=q*np.sqrt(1-e*e)+np.array([0,e,0])
                s.ecarte=0.; W_=W.copy() if hasattr(W,'copy') else np.array(W)
                if getattr(s,'recul',None) is not None: # ecart lisse calcule par cuire()
                    W=W+CF@np.array([np.interp(t,s.rt,s.recul[:,i]) for i in range(3)]); u=W-gT[ua]; L=np.linalg.norm(u)
                    if L>(l1+l2)*.985: W=gT[ua]+u/L*(l1+l2)*.985
                    if 'libre' not in c: W[1]=max(W[1],.1)
                W1=W.copy()
                for _ in range(8 if not getattr(s,'fini',False) else 0): # le pommeau et la lame restent hors du corps : la main s'ecarte juste assez
                    HR=poing('D',la,W,gT[ua]); q0,q1=W+HR@PIED_L,W+HR@POINTE_L; pire=(.004,None)
                    for o,a_,b_,r_ in CAPS:
                        A_,B_=gT[o]+gR[o]@a_,gT[o]+gR[o]@b_; p_,q_=proches(q0,q1,A_,B_); v=p_-q_; d=np.linalg.norm(v); pen=r_+.045-d
                        if pen>pire[0]: pire=(pen,v/max(d,1e-6))
                    if pire[1] is None: break
                    s.ecarte=max(s.ecarte,pire[0]); W=W+pire[1]*pire[0]; u=W-gT[ua]; L=np.linalg.norm(u)
                    if L>(l1+l2)*.985: W=gT[ua]+u/L*(l1+l2)*.985
                    if 'libre' not in c: W[1]=max(W[1],.1)
                s.reste=CF.T@(W-W1); HR=poing('D',la,W,gT[ua]); HD,WD=HR,W
            else:
                pr=float(np.clip(scal(c['prise'],t),0,1)) if 'prise' in c else 0.
                if pr>0:
                    m=WD+HD@EPEE_O-HD[:,2]*POIGNE; W2=m-n(m-gT[ua])*.09; H2=poing('G',HD[:,2],W2,gT[ua]); W2=m-H2@EPEE_G; H2=poing('G',HD[:,2],W2,gT[ua]); W2=m-H2@EPEE_G
                    s.trop=np.linalg.norm(W2-gT[ua])-(l1+l2); W=W+(W2-W)*pr
                elif 'libre' not in c: W=np.array(W); W[1]=plancher(W[1],.05,.02)
            ub=GTb[fa]-GTb[ua]; wb=GTb[ha]-GTb[ua]; pbz=ub-n(wb)*(ub@n(wb)); pd=CF@CFb.T@n(pbz)
            po=direc(c['coude'+C],pd) if 'coude'+C in c else pd
            def main(El,W,C=C,HR_=HR if C=='D' else None,H2=H2 if C=='G' and pr>0 else None): # l'orientation de la main quand le coude est en El
                if C=='D': return HR_
                if 'mor'+C in c: H=ori(c['mor'+C],hd)
                else: # main libre : dans l'axe de l'avant-bras, paume vers le corps
                    f=n(n(W-El)+CF@np.array([0,-.12,.05])); pa=direc(c['paume'],CF@n((-1,0,-.3))) if 'paume' in c else CF@n((-1,0,-.3)); H=main_or('G',f,pa-f*(pa@f))
                return slerpm(H,H2,pr) if H2 is not None else H
            if s.coude is not None: q=s.coude[C]; po=np.array([np.interp(t,s.rt,q[:,i]) for i in range(3)])
            s.bras_[C]=(gT[ua],np.array(W),n(po),l1,l2,CF,[(gT[o]+gR[o]@a_,gT[o]+gR[o]@b2,r_) for o,a_,b2,r_ in CAPS[:4]],main)
            El,W=ik(gT[ua],W,po,l1,l2); HR=main(El,W)
            nb=bras(GTb[ua],GTb[fa],GTb[ha],np.array([0,-1.,0])); nm=bras(gT[ua],El,W,np.array([0,-1.,0]))
            for o,p0,p1,q0,q1 in((ua,GTb[ua],GTb[fa],gT[ua],El),(fa,GTb[fa],GTb[ha],El,W)):
                gR[o]=cadre(n(q1-q0),nm)@cadre(n(p1-p0),nb).T@GRb[o]
            ax=n(W-El); rel=HR@GRb[ha].T@GRb[fa]@gR[fa].T; q=mq(rel); tw=2*np.arctan2(q[:3]@ax,q[3]); ce=0.; tw=(tw-ce+np.pi)%(2*np.pi)-np.pi+ce; s.pt=getattr(s,'pt',{}); v_=s.pt.get(C); tw=tw if v_ is None or abs(t-s.pt.get('t'+C,t))>.05 else tw+2*np.pi*np.round((v_-tw)/(2*np.pi)); s.pt[C]=tw; s.pt['t'+C]=t
            gR[fa]=axe(ax,np.degrees(tw*.55))@gR[fa]; gT[fa]=El; gT[ha]=W; gR[ha]=HR
            s.flex=getattr(s,'flex',{}); s.flex[C]=np.degrees(np.arccos(np.clip(HR[:,1]@ax,-1,1))); s.tw=getattr(s,'tw',{}); s.tw[C]=np.degrees(tw)
        # retour en rotations locales
        for i in ORD:
            if i in gR: R[i]=(gR[PAR[i]] if PAR[i] in gR else fk0(PAR[i]))   .T@gR[i]
        T[HI]=fk0(PAR[HI]).T@(gT[HI]-G0T[PAR[HI]])
        if 'tour' in c: # tout le corps tourne autour du pivot (tourbillon)
            Y=axe((0,1,0),float(scal(c['tour'],t))); pv=np.array(c['pivot'],float); p0=PAR[HI]
            T[HI]=fk0(p0).T@(Y@(gT[HI]-pv)+pv-G0T[p0]); R[HI]=fk0(p0).T@Y@gR[HI]
        for C in 'GD':
            if 'doigts'+C in c:
                q=scal(c['doigts'+C],t); po=scal(c['pouce'+C],t) if 'pouce'+C in c else q
                for d in('index','middle','ring','pinky'):
                    for i in '123': R[b(f'f_{d}.0{i}{CO[C]}')]=R0[b(f'f_{d}.0{i}{CO[C]}')]@axe((1,0,0),q*{'1':62,'2':72,'3':48}[i])
                for i in '123': R[b(f'thumb.0{i}{CO[C]}')]=R0[b(f'thumb.0{i}{CO[C]}')]@axe((1,0,0),po*{'1':20,'2':38,'3':40}[i])
        return R,T
    def pose(s,t):
        w=scal(s.c['contact'],t) if 'contact' in s.c else 0.
        if w<=0: return s.calc(t)
        dh=0.
        for _ in range(3):
            R,T=s.calc(t,dh); GR,GT=fk(R,T); y=peau(GR,GT)[ESTTRONC][:,1].min(); dh-=y
        return s.calc(t,dh*w)
    def cuire(s,fps=60):
        N=int(round(s.duree*fps))+1; s.t=np.arange(N)/fps; s.recul=None; s.fini=False; s.rt=s.t; tot=np.zeros((N,3)); boucle=s.nom.endswith('-loop')
        g=np.exp(-.5*(np.arange(-9,10)/3.2)**2); g/=g.sum()
        for _ in range(7): # ecart de la main, lisse dans le temps : pas d'a-coup quand la lame frole le corps
            r=[]
            for t in s.t: s.calc(t); r.append(s.reste)
            r=np.array(r)
            if np.linalg.norm(r,axis=1).max()<.012: break
            q=np.pad(r,((9,9),(0,0)),mode='wrap' if boucle else 'edge'); l=np.stack([np.convolve(q[:,i],g,'valid') for i in range(3)],1)
            tot=tot+l*1.35; s.recul=tot
        s.fini=True; s.pt={}; s.coude=None; coudes_humains(s,boucle); s.pt={}
        s.P=[s.pose(t) for t in s.t]; s.Dt=np.array([s.D(t) for t in s.t]); return s
def fk0(i): return G0R[i]
# --- ecriture d'un pack
def ecrire(f,gestes,extra=()):
    nod=[{k:v for k,v in x.items() if k not in('mesh','skin')} for x in J['nodes']]; bl=bytearray(); BV=[];AC=[]
    def met(a,t,mm=False,cible=None):
        a=np.asarray(a); 
        while len(bl)%4: bl.append(0)
        v={'buffer':0,'byteOffset':len(bl),'byteLength':a.nbytes}
        if cible: v['target']=cible
        BV.append(v); bl.extend(a.tobytes()); x={'bufferView':len(BV)-1,'componentType':{'f':5126,'H':5123,'B':5121}[a.dtype.char],'count':len(a),'type':t}
        if mm: x['min']=np.atleast_1d(a.min(0)).tolist(); x['max']=np.atleast_1d(a.max(0)).tolist()
        AC.append(x); return len(AC)-1
    sk=J['skins'][0]; ibm=acc(J,B,sk['inverseBindMatrices']); jn=sk['joints']
    tri=np.array([[0,0,0],[.001,0,0],[0,.001,0]],'f'); jo=np.zeros((3,4),'B'); jo[:]=[jn.index(HI),0,0,0]; we=np.zeros((3,4),'f'); we[:,0]=1
    prim={'attributes':{'POSITION':met(tri,'VEC3',True,34962),'JOINTS_0':met(jo,'VEC4',False,34962),'WEIGHTS_0':met(we,'VEC4',False,34962)},'indices':met(np.array([0,1,2],'H'),'SCALAR',False,34963)}
    skin=dict(sk); skin['inverseBindMatrices']=met(ibm.astype('f'),'MAT4')
    k=ID['Corps']; nod[k]={'name':'Mannequin','mesh':0,'skin':0}; e=ID['Equipement']; nod[ID['Rig']]['children']=[c for c in nod[ID['Rig']]['children'] if c!=e]; nod[e]={'name':'Vide'}
    an=[]
    for g in gestes:
        ti=met(g.t.astype('f'),'SCALAR',True); ch=[];sa=[]
        for i in ORD:
            if not NN[i].startswith('DEF-'): continue
            q=[mq(P[0][i]) for P in g.P]
            for m in range(1,len(q)):
                if q[m]@q[m-1]<0: q[m]=-q[m]
            sa.append({'input':ti,'interpolation':'LINEAR','output':met(np.array(q,'f'),'VEC4')}); ch.append({'sampler':len(sa)-1,'target':{'node':i,'path':'rotation'}})
        sa.append({'input':ti,'interpolation':'LINEAR','output':met(np.array([P[1][HI] for P in g.P],'f'),'VEC3')}); ch.append({'sampler':len(sa)-1,'target':{'node':HI,'path':'translation'}})
        an.append({'name':g.nom,'channels':ch,'samplers':sa})
    while len(bl)%4: bl.append(0)
    j={'asset':{'version':'2.0','generator':'moteur.py'},'scene':0,'scenes':J['scenes'],'nodes':nod,'meshes':[{'name':'Mannequin','primitives':[prim]}],'skins':[skin],'animations':an,'accessors':AC,'bufferViews':BV,'buffers':[{'byteLength':len(bl)}]}
    s=json.dumps(j).encode(); s+=b' '*(-len(s)%4)
    open(f,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(s)+len(bl))+struct.pack('<I4s',len(s),b'JSON')+s+struct.pack('<I4s',len(bl),b'BIN\0')+bytes(bl))
