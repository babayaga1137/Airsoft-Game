#!/usr/bin/env python3
"""Monta os sons de passos e de folhagem em audio/ a partir de gravações reais (tools/fontes/default_*.ogg, ver CREDITOS.md).
Todos saem com a mesma intensidade percebida; a diferença de volume entre os pisos fica em Sfx.LEVEL.
Precisa de ffmpeg, numpy e scipy."""
import os,subprocess,numpy as np,scipy.signal as S,wave
R=os.path.dirname(os.path.abspath(__file__)); OUT=R+"/../audio"; SR=32000; rng=np.random.default_rng(5)
def src(f): return np.frombuffer(subprocess.run(["ffmpeg","-loglevel","error","-i",f"{R}/fontes/default_{f}.ogg","-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True,check=True).stdout,"<f4").astype(float)
def flt(y,f,k): return S.sosfilt(S.butter(2,f,k,fs=SR,output="sos"),y)
def pitch(y,k): n=int(len(y)/k); return np.interp(np.arange(n)*k,np.arange(len(y)),y)
def loud(y): e=np.convolve(flt(y,250,"high")**2,np.ones(int(.04*SR))/(.04*SR),"same"); return np.sqrt(e.max())
def trim(y):                       # começa no contato, para o som bater com o pé
    i=np.argmax(np.abs(y)>np.abs(y).max()*.04); return y[max(0,i-int(.004*SR)):].copy()
def fade(y,a=.002,b=.05): y=y.copy(); n,m=int(a*SR),min(int(b*SR),len(y)//2); y[:n]*=np.linspace(0,1,n); y[-m:]*=np.linspace(1,0,m)**1.5; return y
def mix(n,*p):
    o=np.zeros(int(n*SR))
    for y,t,g in p: i=int(t*SR); m=min(len(y),len(o)-i); o[i:i+m]+=y[:m]/loud(y)*g
    return o
def save(n,y):
    y=np.tanh(fade(y)/loud(y)*.16/.9)*.9
    with wave.open(f"{OUT}/{n}.wav","wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y*32000).astype("<i2").tobytes())
g=lambda n,k: [trim(src(f"{n}.{i+1}")) for i in range(k)]
grass,dirt,grav,wood,metal,hard,snow=g("grass_footstep",3),g("dirt_footstep",2),g("gravel_footstep",4),g("wood_footstep",2),g("metal_footstep",3),g("hard_footstep",3),g("snow_footstep",5)
snap=trim(src("dig_snappy"))
def heel(f): t=np.arange(int(.09*SR))/SR; return np.sin(2*np.pi*(f*np.exp(-t*20)+f*.6)*t)*np.exp(-t*45)      # peso do corpo no contato
for i in range(4):
    k=[1,.94,1.05,.98][i]
    save(f"passo_grama_{i+1}",mix(.42,(pitch(flt(grass[i%3],6500,"low"),k),0,1),(heel(85),.004,.10)))
    save(f"passo_terra_{i+1}",mix(.36,(pitch(flt(dirt[i%2],5000,"low"),k*.95),0,1),(heel(80),.003,.16)))
    # folhas secas: estalos curtos e agudos sobre o passo na grama
    save(f"passo_folhas_{i+1}",mix(.45,(pitch(grass[(i+1)%3],k),0,.6),(flt(pitch(snow[i],1.25*k),900,"high"),.01,.8),(flt(pitch(snap,1.3*k),1500,"high"),.05,.45),(heel(80),.004,.08)))
    save(f"passo_brita_{i+1}",mix(.42,(pitch(grav[i],1),0,1),(pitch(grav[(i+2)%4],1.08),.07,.45),(heel(80),.003,.08)))
    save(f"passo_madeira_{i+1}",mix(.30,(pitch(wood[i%2],k*.92),0,1),(heel(130),.002,.35),(pitch(wood[(i+1)%2],k*1.2),.075,.25)))
    save(f"passo_metal_{i+1}",mix(.40,(pitch(metal[i%3],k*.95),0,1),(heel(120),.002,.2),(pitch(metal[(i+1)%3],k*1.15),.08,.3)))
    save(f"passo_concreto_{i+1}",mix(.28,(pitch(hard[i%3],k),0,1),(heel(95),.002,.12)))
    # corpo atravessando um arbusto: vários toques de folha e galho fino em sequência
    p=[(pitch(snap,rng.uniform(.75,1.35)),t+rng.uniform(0,.03),rng.uniform(.5,1)*np.sin(np.pi*(t+.08)/.62)) for t in np.arange(0,.42,.06)]
    save(f"moita_{i+1}",fade(mix(.70,*p,(pitch(grass[i%3],.9),.02,.5),(pitch(grass[(i+1)%3],1.1),.2,.45)),.03,.18))
for i in range(3): save(f"folha_{i+1}",flt(pitch(snap,1.5+.2*i),1200,"high")[int(.01*SR*i):][:int(.11*SR)])                 # BB batendo em folhas
