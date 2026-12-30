#!/usr/bin/env python3
"""Grito "não pegou, hein!" do highlander: uma gravação enviada pelo dono do projeto, que autorizou o uso no jogo, em cinco vozes.
O WORLD separa altura, timbre e sopro da voz; cada pessoa tem a sua altura, o seu trato vocal, ritmo e entonação.
Dependências: pyworld soundfile scipy numpy.
  python tools/negou.py          de tools/fontes/negou.wav para audio/negou_V_T.wav (V voz, T tomada)"""
import os,numpy as np,soundfile as sf,scipy.signal as S,pyworld as W
D=os.path.dirname(os.path.abspath(__file__)); OUT=os.path.join(D,'..','audio'); SR=24000
# trato vocal (menor que 1: pessoa maior), altura da voz, duração, sopro a mais
V=[(1.0,1.0,1.0,0.0),(.87,.66,1.08,0.0),(1.13,1.20,1.0,0.0),(.93,.80,1.0,.30),(1.09,.74,1.0,.10)]
# tomada: duração, força da entonação, quanto a altura sobe (+) ou cai (-) no "hein"
T=[(1.0,1.0,0.0),(.92,1.3,-.10)]
x,sr=sf.read(D+'/fontes/negou.wav'); x=x.astype(float)
f0,t=W.harvest(x,sr,f0_floor=90,f0_ceil=400); f0=W.stonemask(x,f0,t,sr); sp=W.cheaptrick(x,f0,t,sr); ap=W.d4c(x,f0,t,sr)
F=np.arange(sp.shape[1])*sr/2/(sp.shape[1]-1); n=len(f0); u=np.linspace(0,1,n); med=np.median(f0[f0>0])
for i,(k,alto,dur,sopro) in enumerate(V):
    for j,(d2,ent,fim) in enumerate(T):
        if i==0 and j==0: y=x.copy()                 # a gravação como ela é
        else:
            f=np.where(f0>0,med*(np.maximum(f0,1)/med)**ent*alto*(1+fim*np.clip((u-.6)/.4,0,1)),0)
            q=np.stack([np.interp(F/k,F,r) for r in sp]); a=np.stack([np.interp(F/k,F,r) for r in ap]); a=a+(1-a)*sopro*np.clip(F/4000,0,1)
            g=np.linspace(0,n-1,int(n*dur*d2)); r=g.round().astype(int)
            y=W.synthesize(f[r].copy(order='C'),q[r].copy(order='C'),a[r].copy(order='C'),sr)
        y=S.resample_poly(y,SR,sr); y=S.sosfilt(S.butter(2,110,'high',fs=SR,output='sos'),y)
        y=y+.35*S.sosfilt(S.butter(2,[1500,4500],'band',fs=SR,output='sos'),y)       # presença, para atravessar a mata
        env=np.sqrt(S.sosfilt(S.butter(1,12,fs=SR,output='sos'),y**2).clip(1e-9)); y=y*(env/env.max()+.12)**-.3; y=np.tanh(y/np.abs(y).max()*1.3)
        m=int(.03*SR); y[:120]*=np.linspace(0,1,120); y[-m:]*=np.linspace(1,0,m)
        w=np.concatenate([y,np.zeros(int(.14*SR))]); z=w.copy()
        for d,g in((.043,.07),(.071,.05),(.113,.03)): c=int(d*SR); z[c:]+=w[:-c]*g      # eco curto das árvores
        sf.write(f'{OUT}/negou_{i}_{j}.wav',z/np.abs(z).max()*.94,SR,subtype='PCM_16'); print(i,j,round(len(z)/SR,2),'s')
