"""Dit, geste par geste, si les bras du boss restent possibles pour un homme.
    python3 verifier_les_bras.py            tous les gestes
    python3 verifier_les_bras.py charge     un seul
Une image est comptee quand la gene depasse 1 : avant-bras tordu au-dela d'environ 85 degres, poignet plie de
cote de plus de 40, bras trop loin derriere le dos, coude dans le torse (voir `gene` dans moteurb.py)."""
import sys
from gestes_boss import *

def mesurer(geste):
    pires={}
    for C in 'DG':
        L=[]
        for (R,T) in geste.P:
            GR,GT=fk(R,T); CF=GR[S3]@G0R[S3].T; S_,El,W=(GT[os_(x,C)] for x in('upper_arm','forearm','hand')); HR=GR[os_('hand',C)]
            L.append((gene(C,S_,W,El,HR,CF,[]),humain(C,S_,W,El,HR,CF)))
        k=max(range(len(L)),key=lambda i:L[i][0]); pires[C]=(sum(x[0]>1 for x in L),len(L),L[k][0],geste.t[k],L[k][1])
    return pires

if __name__=='__main__':
    for f in TOUS+CINE:
        if len(sys.argv)>1 and f.__name__ not in sys.argv[1:]: continue
        g=f().cuire(60); s=f'{g.nom:18s}'
        for C,(nb,total,pire,t,h) in mesurer(g).items():
            s+=f"| {'droit ' if C=='D' else 'gauche'} {nb:3d}/{total:<3d} pire {pire:4.1f} a {t:.2f} s (torsion {h[0]:+.0f}, poignet {h[1]:+.0f} / {h[2]:+.0f}) "
        print(s,flush=True)
