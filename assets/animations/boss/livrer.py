"""Ecrit les gestes dans le modele du jeu et dans le fichier de la cinematique.
   python3 livrer.py            (dans ce jeu)
   python3 livrer.py autre_dossier_du_jeu"""
import multiprocessing, os, sys; from gestes_boss import *
import gestes_boss as GB
racine=sys.argv[1] if len(sys.argv)>1 else G
D=racine+'/assets/modeles/monstres/'
def greffer(f,gestes,garder=()):
    """le modele (maillages, images, os) avec seulement les gestes `garder` et les nouveaux."""
    bl=bytearray(); BV=[];AC=[];ma={};mv={}
    def vue(i):
        if i not in mv:
            v=dict(J['bufferViews'][i]); o=v.get('byteOffset',0)
            while len(bl)%4: bl.append(0)
            v['byteOffset']=len(bl); bl.extend(B[o:o+v['byteLength']]); BV.append(v); mv[i]=len(BV)-1
        return mv[i]
    def ac(i):
        if i not in ma: a=dict(J['accessors'][i]); a['bufferView']=vue(a['bufferView']); AC.append(a); ma[i]=len(AC)-1
        return ma[i]
    def met(a,t,mm=False):
        while len(bl)%4: bl.append(0)
        BV.append({'buffer':0,'byteOffset':len(bl),'byteLength':a.nbytes}); bl.extend(a.tobytes()); x={'bufferView':len(BV)-1,'componentType':5126,'count':len(a),'type':t}
        if mm: x['min']=[float(a.min())]; x['max']=[float(a.max())]
        AC.append(x); return len(AC)-1
    j=json.loads(json.dumps(J))
    for m in j['meshes']:
        for p in m['primitives']:
            p['attributes']={k:ac(v) for k,v in p['attributes'].items()}
            if 'indices' in p: p['indices']=ac(p['indices'])
            if 'targets' in p: p['targets']=[{k:ac(v) for k,v in t.items()} for t in p['targets']]
    for s in j['skins']: s['inverseBindMatrices']=ac(s['inverseBindMatrices'])
    for i in j.get('images',[]): i['bufferView']=vue(i['bufferView'])
    A=[]
    for a in j['animations']:
        if a['name'] in garder:
            for s in a['samplers']: s['input']=ac(s['input']); s['output']=ac(s['output'])
            A.append(a)
    for g in gestes:
        ti=met(g.t.astype('f'),'SCALAR',True); ch=[];sa=[]
        for i in ORD:
            if not NN[i].startswith('DEF-'): continue
            q=[mq(P[0][i]) for P in g.P]
            for m in range(1,len(q)):
                if q[m]@q[m-1]<0: q[m]=-q[m]
            sa.append({'input':ti,'interpolation':'LINEAR','output':met(np.array(q,'f'),'VEC4')}); ch.append({'sampler':len(sa)-1,'target':{'node':i,'path':'rotation'}})
        sa.append({'input':ti,'interpolation':'LINEAR','output':met(np.array([P[1][HI] for P in g.P],'f'),'VEC3')}); ch.append({'sampler':len(sa)-1,'target':{'node':HI,'path':'translation'}})
        A.append({'name':g.nom,'channels':ch,'samplers':sa})
    j.update(animations=A,accessors=AC,bufferViews=BV,buffers=[{'byteLength':0}])
    while len(bl)%4: bl.append(0)
    j['buffers'][0]['byteLength']=len(bl); s=json.dumps(j).encode(); s+=b' '*(-len(s)%4)
    open(f,'wb').write(struct.pack('<4sII',b'glTF',2,28+len(s)+len(bl))+struct.pack('<I4s',len(s),b'JSON')+s+struct.pack('<I4s',len(bl),b'BIN\0')+bytes(bl))
def cuire(i): # le geste i, sans ses fonctions internes (elles ne passent pas d'un processus a l'autre)
    g=(TOUS+CINE)[i]().cuire(60); g.bras_={}; g.base=None; return g
N=range(len(TOUS+CINE))
if 'fork' in multiprocessing.get_all_start_methods(): # un geste par coeur : 45 s au lieu de 3 min
    with multiprocessing.get_context('fork').Pool(os.cpu_count()) as q: X=q.map(cuire,N,chunksize=1)
else: X=[cuire(i) for i in N] # Windows
GESTES,C=X[:len(TOUS)],X[len(TOUS):]
greffer(D+'chevalier_neant.glb',GESTES,('touche','etourdi-loop')); ecrire(D+'chevalier_neant_cinematique.glb',C)
for g in GESTES+C: print(g.nom,round(g.duree,3),end=' ; ')
