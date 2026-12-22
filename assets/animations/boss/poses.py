from moteurb import *
Z=(0,0,0)
def base(t): return BASE
BASE=(list(R0),list(T0))
# une pose : b bassin(monde) hr rotation bassin do dos te tete mD main droite la lame pr prise mG main gauche cD/cG coudes pG/pD pieds fG/fD rotation des pieds
DEF=dict(b=(0,.79,0),hr=Z,do=Z,te=Z,mD=('w',(-.42,.80,-.2)),la=('w',(-.3,-.36,-.88)),pr=0,mG=('c',(.42,-.36,.12)),cD=('c',(-.75,-.35,-.6)),cG=('c',(.75,-.35,-.6)),
  pG=(.24,.104,.20),pD=(-.26,.104,-.24),fG=(0,14,0),fD=(0,-26,0),oG=0,oD=0,dG=.55,vG=Z,vD=Z,sp=0,D=Z,rg=.85,gG=(.12,0,1),gD=(-.12,0,1),pa=('c',(-1,0,-.3)))
def P(p=None,**k): q=dict(DEF if p is None else p); q.update(k); return q
CAN=dict(b='bassin',hr='hrot',do='dos',te='tete',mD='mainD',la='lame',pr='prise',mG='mainG',cD='coudeD',cG='coudeG',pG='piedG',pD='piedD',fG='protG',fD='protD',oG='orteilG',oD='orteilD',dG='doigtsG',vG='clavG',vD='clavD',sp='pesp',D='D',rg='regard',pa='paume',gG='genouG',gD='genouD')
RET=dict(b=-.02,hr=-.02,mD=.0,la=.015,te=.02) # le bassin part avant, la lame traine
def geste(nom,cles,ret=1.,plus=None,**k):
    """cles : [(t,pose)] ; plus : {canal:[(t,valeur)]} remplace tout un canal."""
    dur=cles[-1][0]; c={}; plus=plus or {}
    for a,nm in CAN.items():
        if a in plus: L=plus[a]
        else:
            r=RET.get(a,0.)*ret; L=[(t if i in(0,len(cles)-1) else t+r,p[a]) for i,(t,p) in enumerate(cles) if a in p]
        if a=='b' or a in('pG','pD'): L=[(t,None if v is None else (v if isinstance(v[0],str) else ('w',tuple(v)))) for t,v in L]
        if L: c[nm]=L
    for a in('tour',):
        if a in plus: c[a]=plus[a]
    if 'pivot' in k: c['pivot']=k.pop('pivot')
    c['doigtsD']=[(0,.92)]; c['pouceD']=[(0,.85)]
    g=Geste(nom,dur,base,**c,**k); return g
