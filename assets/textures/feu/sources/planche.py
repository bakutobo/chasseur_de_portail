import numpy as np
from PIL import Image
D='../'   # A lancer dans ce dossier, apres : python3 sim.py flamme fl.npz ; python3 sim.py explosion ex.npz 2 3
import os;os.makedirs(D,exist_ok=True)
def faire(a,nom,w,h):
    k=.9; A=Image.new('RGB',(w*8,h*8)); mx=0
    for i in range(64):
        L,Tc,op,cl=a[i]; R=np.sqrt(1-np.exp(-L*k)); B=np.clip(Tc/1.35,0,1)*(L>1e-3)
        t=np.stack([R,op,B],-1); im=Image.fromarray((np.clip(t,0,1)*255+.5).astype(np.uint8)).resize((w,h),Image.BICUBIC)
        A.paste(im,(w*(i%8),h*(i//8)))
    A.save(D+nom); print(nom,A.size,os.path.getsize(D+nom)//1024,'Ko')
a=np.load('fl.npz')['a']; n=16   # boucle : la fin se fond dans le debut
b=a[:64].copy()
for i in range(n):
    f=i/n; b[i]=a[i]*f+a[64+i]*(1-f)
faire(b,'flammes.png',128,192)
e=np.load('ex.npz')['a'][:,:,34:130]   # carre
faire(e,'explosion.png',128,128)
