#!/usr/bin/env python3
"""Gritos de "morto!" com voz neural (Chatterbox Multilingual, Resemble AI, MIT).
Dependências: chatterbox-tts piper-tts faster-whisper librosa soundfile scipy. Rode numa pasta vazia com ref/ e raw/,
com frases de referência em ref/faber.wav, ref/cadu.wav e ref/jeff.wav (vozes pt_BR do Piper). Uns 7 GB de memória.
  python gritos.py gera      frases inteiras de quem foi atingido, em 12 vozes
  python gritos.py escolhe   recorta cada "morto" e confere com um reconhecedor de fala
  python gritos.py acaba     escolhe os 16 mais diferentes e dá o acabamento
Para usar gravações próprias, basta trocar audio/morto_XX.wav (WAV mono)."""
import sys
ETAPA=sys.argv[1] if len(sys.argv)>1 else ''
if ETAPA=='gera':
    import torch,soundfile as sf,os,librosa,json,random
    torch.set_num_threads(2)
    _l=torch.load; torch.load=lambda *a,**k:_l(*a,**{**k,'map_location':'cpu'})
    from chatterbox.mtl_tts import ChatterboxMultilingualTTS
    # vozes de referência: as três do Piper e versões com trato vocal maior ou menor
    R={}
    for n in ('faber','cadu','jeff'):
        y,sr=librosa.load(f'ref/{n}.wav',sr=None)
        for tag,k in (('',1.0),('_a',1.13),('_g',.93),('_f',1.24)):
            p=f'ref/{n}{tag}.wav'
            if tag and not os.path.exists(p):
                z=librosa.resample(y,orig_sr=int(sr*k),target_sr=sr); sf.write(p,librosa.effects.time_stretch(z,rate=1/k),sr)
            R[n+tag]=p
    T=["Ai, me acertaram! Morto! Morto!","Morto! Morto! Parem de atirar!","Ah, não! Tô morto! Morto!","Droga! Morto!","Pegou, pegou! Morto!","Ei, ei, ei! Morto! Morto!","Beleza, boa! Morto.","Nossa, morto! Morto!"]
    m=ChatterboxMultilingualTTS.from_pretrained(device='cpu')
    random.seed(4); jobs=[]
    for i,(v,p) in enumerate(R.items()):
        for j in range(4): jobs.append((v,p,T[(i*3+j)%8],[.9,1.3,1.7,1.1][j],[.4,.3,.3,.5][j]))
    random.shuffle(jobs)
    for k,(v,p,t,ex,cfg) in enumerate(jobs):
        f=f'raw/{k:02d}_{v}.wav'
        if os.path.exists(f): continue
        torch.manual_seed(100+k)
        try: w=m.generate(t,language_id='pt',audio_prompt_path=p,exaggeration=ex,cfg_weight=cfg,temperature=.85)
        except Exception as e: print('erro',f,e,flush=True); continue
        sf.write(f,w.squeeze().numpy(),m.sr); json.dump([v,t,ex,cfg],open(f+'.json','w')); print(k,v,ex,round(w.shape[-1]/m.sr,1),flush=True)

elif ETAPA=='escolhe':
    import glob,json,re,sys,numpy as np,soundfile as sf,librosa
    from faster_whisper import WhisperModel
    W=WhisperModel('small',device='cpu',compute_type='int8',cpu_threads=2)
    def tr(y,sr,words=True):
        y=librosa.resample(y,orig_sr=sr,target_sr=16000).astype('float32')
        s,_=W.transcribe(y,language='pt',word_timestamps=words,beam_size=5,condition_on_previous_text=False,vad_filter=False)
        return list(s)
    out=json.load(open('cand.json')) if glob.glob('cand.json') else {}
    for f in sorted(glob.glob('raw/[0-9]*.wav')):
        if f in out or not glob.glob(f+'.json'): continue
        y,sr=sf.read(f); r=[]
        env=librosa.feature.rms(y=y,frame_length=int(.02*sr)//2*2,hop_length=int(.005*sr))[0]; env/=env.max()+1e-9
        for s in tr(y,sr):
            for w in s.words or []:
                if re.sub(r'\W','',w.word.lower())!='morto': continue
                a,b=int(w.start/.005),int(w.end/.005)
                # ajusta às quedas de energia em volta da palavra
                lo=max(0,a-24); a2=lo+int(np.argmin(env[lo:min(len(env),a+16)]))
                hi=min(len(env),b+50); b0=min(b,hi-1); q=[i for i in range(max(b0-10,a2+30),hi) if env[i]<.05]; b2=q[0] if q else b0+int(np.argmin(env[b0:hi]))
                c=y[int(a2*.005*sr):int(b2*.005*sr)]
                if not .28*sr<len(c)<1.5*sr: continue
                pad=np.concatenate([np.zeros(sr//3),c,np.zeros(sr//3)]); t=''.join(x.text for x in tr(pad,sr,False)).strip()
                f0=librosa.yin(c,fmin=70,fmax=600,sr=sr); r.append(dict(p=round(float(w.probability),2),a=a2*.005,b=b2*.005,ouvi=t,f0=int(np.median(f0)),sobe=int(np.percentile(f0,90)-np.percentile(f0,10))))
        out[f]=r; print(f,json.load(open(f+'.json'))[2],r,flush=True); json.dump(out,open('cand.json','w'))

elif ETAPA=='acaba':
    import json,re,os,glob,sys,numpy as np,soundfile as sf,librosa,scipy.signal as S
    C=json.load(open('cand.json')); ok=lambda c: re.sub(r'\W','',c['ouvi'].lower())=='morto' and c['p']>.6
    one=[];two=[]
    for f,r in C.items():
        if f[4:6] in ('34','43'): continue        # reprovados na conferência
        v=os.path.basename(f)[3:-4]
        for c in r:
            if ok(c): one.append((f,v,c['a'],c['b'],c['f0'],c['sobe'],c['p']))
        for a,b in zip(r,r[1:]):
            if ok(a) and ok(b) and b['a']-a['b']<.35: two.append((f,v,a['a'],b['b'],a['f0'],a['sobe'],a['p']))
    print(len(one),'simples',len(two),'duplos')
    def far(pool,n,used):          # escolhe o mais diferente do que já foi escolhido
        out=[]
        key=lambda x:np.array([np.log2(x[4])*3,min(x[5],250)/90,(x[3]-x[2])*3])
        while pool and len(out)<n:
            s=lambda x:min([np.linalg.norm(key(x)-key(y))+(1.2 if x[1]!=y[1] else 0) for y in used+out] or [9])+x[6]*.5
            b=max(pool,key=s); out.append(b); pool=[x for x in pool if x[0]!=b[0]]
        return out
    D=far(two,4,[]); U=far([x for x in one if x[0] not in [d[0] for d in D]],12,D)
    OUT=os.path.join(os.path.dirname(os.path.abspath(sys.argv[0])),'..','audio'); [os.remove(x) for x in glob.glob(OUT+'/morto_*')]
    SR=24000
    for i,(f,v,a,b,f0,sb,p) in enumerate(U+D):
        y,sr=sf.read(f); y=y[int(a*sr):int(min(b+.03,len(y)/sr)*sr)]
        k=[1.0,1.06,1.10,1.0][i%4]                      # um pouco mais alto e rápido, como quem fala alto
        y=librosa.resample(y,orig_sr=int(sr*k),target_sr=SR)
        e=np.abs(y)>np.abs(y).max()*.02; j=np.nonzero(e)[0]; y=y[max(0,j[0]-120):j[-1]+400]
        y=S.sosfilt(S.butter(2,130,'high',fs=SR,output='sos'),y)
        y=y+.55*S.sosfilt(S.butter(2,[1500,4200],'band',fs=SR,output='sos'),y)      # voz projetada: mais presença
        env=np.sqrt(S.sosfilt(S.butter(1,18,fs=SR,output='sos'),y**2).clip(1e-9)); y=y*(env/env.max()+.05)**-.35
        y=np.tanh(y/np.abs(y).max()*1.5)
        n=int(.006*SR); m=int(.035*SR); y[:n]*=np.linspace(0,1,n); y[-m:]*=np.linspace(1,0,m)
        w=np.concatenate([y,np.zeros(int(.16*SR))]); z=w.copy()
        for d,g in((.043,.09),(.071,.06),(.113,.035)): q=int(d*SR); z[q:]+=w[:-q]*g          # eco curto das árvores
        sf.write(f'{OUT}/morto_{i+1:02d}.wav',z/np.abs(z).max()*.94,SR,subtype='PCM_16'); print(i+1,v,'duplo' if i>=12 else '',f0,'Hz',round(len(z)/SR,2),'s')
    from faster_whisper import WhisperModel
    W=WhisperModel('small',device='cpu',compute_type='int8',cpu_threads=2)
    for f in sorted(glob.glob(OUT+'/*.wav')):
        y,_=librosa.load(f,sr=16000); y=np.concatenate([np.zeros(5000),y,np.zeros(5000)]).astype('float32')
        s,_=W.transcribe(y,language='pt',beam_size=5); print(os.path.basename(f),[x.text for x in s])

else:
    print(__doc__)
