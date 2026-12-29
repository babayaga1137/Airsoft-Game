#!/usr/bin/env python3
"""Gritos de socorro ("médico!" e "ajuda!") do abatido: voz sintética do Piper levada a grito com o WORLD.
Dependências: "sherpa-onnx<2" pyworld soundfile scipy numpy. Modelos (GitHub, k2-fsa/sherpa-onnx, versão tts-models):
vits-piper-pt_BR-{faber,cadu,jeff}-medium, gravações CC0. Para conferir a fala: sherpa-onnx-whisper-small (asr-models).
  python tools/socorro.py PASTA_DOS_MODELOS
Para usar gravações próprias, basta trocar audio/socorro_V_F_T.wav (V voz, F 0 médico e 1 ajuda, T tomada)."""
import sys,os,glob,re,unicodedata,numpy as np,soundfile as sf,scipy.signal as S,pyworld as W,sherpa_onnx as so
if len(sys.argv)!=2: sys.exit(__doc__)
M=sys.argv[1]; OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','audio'); SR=24000
V=[('faber',1.0,1.55),('cadu',1.0,1.6),('jeff',1.0,1.5),('faber',1.12,1.75),('cadu',.92,1.4)]      # voz, trato vocal, altura
T=['Médico!','Ajuda!']; OK=[('medico',),('ajuda',)]
w=glob.glob(M+'/sherpa-onnx-whisper-small')[0]
rec=so.OfflineRecognizer.from_whisper(encoder=w+'/small-encoder.int8.onnx',decoder=w+'/small-decoder.int8.onnx',tokens=w+'/small-tokens.txt',language='pt',num_threads=4)
def ouve(y,sr):
    s=rec.create_stream(); p=np.zeros(sr//2); s.accept_waveform(sr,np.concatenate([p,y,p]).astype('float32')); rec.decode_stream(s)
    return re.sub(r'[^a-z ]','',unicodedata.normalize('NFD',s.result.text.lower())).strip()
def grito(x,sr,k,alto,longo):
    x=x.astype(float); f0,t=W.harvest(x,sr,f0_floor=60,f0_ceil=500); sp=W.cheaptrick(x,f0,t,sr); ap=W.d4c(x,f0,t,sr)
    n=len(f0); v=np.nonzero(f0>0)[0]; a,b=v[0],v[-1]; u=np.linspace(0,1,b-a+1)
    # sobe na sílaba forte, cai no fim; a última vogal é esticada
    f=f0.copy(); med=np.median(f0[v]); seg=f[a:b+1]; seg[seg>0]=med*(seg[seg>0]/med)**1.3*alto*(1+.18*np.sin(np.pi*np.clip(u[seg>0]*1.2,0,1))-.12*u[seg>0]); f[a:b+1]=seg
    F=np.arange(sp.shape[1])*sr/2/(sp.shape[1]-1)
    sp=np.stack([np.interp(F/k,F,r) for r in sp])*(10**(np.clip(np.log2(np.maximum(F,1)/500),0,3)*5/10))[None]      # grito: mais energia nos agudos
    j=a+int((b-a)*.80); idx=np.concatenate([np.arange(0,j),np.linspace(j,b,int((b-j)*longo)),np.arange(b,n)]); i=idx.astype(int).clip(0,n-1)
    y=W.synthesize(f[i].copy(order='C'),sp[i].copy(order='C'),ap[i].copy(order='C'),sr)
    e=np.nonzero(np.abs(y)>np.abs(y).max()*.02)[0]; y=y[max(0,e[0]-100):e[-1]+300]
    y=S.resample_poly(y,SR,sr); y=S.sosfilt(S.butter(2,150,'high',fs=SR,output='sos'),y)
    y=y+.6*S.sosfilt(S.butter(2,[1400,4000],'band',fs=SR,output='sos'),y)
    env=np.sqrt(S.sosfilt(S.butter(1,18,fs=SR,output='sos'),y**2).clip(1e-9)); y=y*(env/env.max()+.05)**-.4; y=np.tanh(y/np.abs(y).max()*2.0)
    m=int(.03*SR); y[:100]*=np.linspace(0,1,100); y[-m:]*=np.linspace(1,0,m)
    q=np.concatenate([y,np.zeros(int(.14*SR))]); z=q.copy()
    for d,g in((.043,.09),(.071,.06),(.113,.035)): c=int(d*SR); z[c:]+=q[:-c]*g
    return z/np.abs(z).max()*.94
tts={}
for i,(v,k,alto) in enumerate(V):
    if v not in tts:
        d=f'{M}/vits-piper-pt_BR-{v}-medium'; tts[v]=so.OfflineTts(so.OfflineTtsConfig(model=so.OfflineTtsModelConfig(vits=so.OfflineTtsVitsModelConfig(model=glob.glob(d+'/*.onnx')[0],tokens=d+'/tokens.txt',data_dir=d+'/espeak-ng-data',noise_scale=.8,noise_scale_w=.9),num_threads=4)))
    for j,t in enumerate(T):
        n=0
        for tent in range(24):
            g=tts[v].generate(t,speed=[.95,1.05,.85][tent%3]); x=np.array(g.samples)
            y=grito(x,g.sample_rate,k,alto*(1+.06*n),[1.8,1.2][n%2]); o=ouve(y,SR)
            if o.split()[:1] and all(p in OK[j] for p in o.split()) and .4<len(y)/SR<1.5:
                sf.write(f'{OUT}/socorro_{i}_{j}_{n}.wav',y,SR,subtype='PCM_16'); print(i,v,t,o,round(len(y)/SR,2),'s',flush=True); n+=1
                if n==2: break
        if n<2: print('FALTOU',i,v,t,n,'ouvi',o,flush=True)
