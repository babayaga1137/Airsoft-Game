#!/usr/bin/env python3
"""Monta os sons de recarga em audio/re_*.wav a partir de gravações reais (tools/fontes/, ver CREDITOS.md):
Cloud-10 (ferrolho), CosmicEmbers (metal tinindo), passo no metal e folhagem do Minetest, mais atrito e corpo sintéticos.
Um arquivo por gesto; o momento de cada um está em Recarga.SOUND. Precisa de ffmpeg, numpy e scipy."""
import os,subprocess,numpy as np,scipy.signal as S,wave
R=os.path.dirname(os.path.abspath(__file__)); OUT=R+"/../audio"; SR=32000; rng=np.random.default_rng(9)
def src(f): return np.frombuffer(subprocess.run(["ffmpeg","-loglevel","error","-i",f"{R}/fontes/{f}","-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True,check=True).stdout,"<f4").astype(float)
def flt(y,f,k): return S.sosfilt(S.butter(2,f,k,fs=SR,output="sos"),y)
def pitch(y,k): n=int(len(y)/k); return np.interp(np.arange(n)*k,np.arange(len(y)),y)
def fade(y,a=.001,b=.03): y=y.copy(); n,m=int(a*SR),min(int(b*SR),len(y)//2); y[:n]*=np.linspace(0,1,n); y[-m:]*=np.linspace(1,0,m)**1.5; return y
def cut(y,a,b): return y[int(a*SR):int(b*SR)].copy()
n1=lambda q:q/np.abs(q).max()
T=lambda d:np.arange(int(d*SR))/SR
def mix(d,*p):                     # (som, instante, volume)
    o=np.zeros(int(d*SR))
    for y,t,g in p: i=int(t*SR); m=min(len(y),len(o)-i); o[i:i+m]+=n1(y)[:m]*g
    return o
def loud(y): e=np.convolve(flt(y,300,"high")**2,np.ones(int(.03*SR))/(.03*SR),"same"); return np.sqrt(e.max())
def save(n,y,g=1.0):               # g: volume em relação aos outros gestos
    y=np.tanh(fade(y)/loud(y)*.17*g/.9)*.9
    with wave.open(f"{OUT}/re_{n}.wav","wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y*32000).astype("<i2").tobytes())
b=src("545958_cloud10.mp3"); c=src("387482_cosmicembers.mp3"); m=[src(f"default_metal_footstep.{i}.ogg") for i in (1,2,3)]; leaf=src("default_dig_snappy.ogg")
def at(y,a,z):                     # do contato (pico) em diante
    s=cut(y,a,z); p=int(np.argmax(np.abs(s))); return s[max(0,p-int(.003*SR)):]
A=fade(at(b,.79,.93)); B=fade(at(b,.98,1.17)); C=fade(at(c,.07,.34),.001,.12)
def clack(k,d=.09): return fade(pitch(A,k)[:int(d*SR)],.001,.03)       # peça metálica batendo no fim do curso
def lock(k,d=.12): return fade(pitch(B,k)[:int(d*SR)],.001,.04)        # trava entrando
def tick(k): return fade(flt(pitch(B,k),1800,"high")[:int(.018*SR)],.0005,.012)      # botão, dente de trava
def ring(k,d=.2): return fade(flt(pitch(C,k),900,"high")[:int(d*SR)],.004,.1)        # mola e metal tinindo
def tin(i,k): return fade(flt(pitch(m[i],k),350,"high"),.001,.05)      # chapa fina
def modes(d,*q): t=T(d); return sum(np.sin(2*np.pi*f*t+i)*np.exp(-t*e)*g for i,(f,e,g) in enumerate(q))*np.clip(t/.0008,0,1)
def body(f): t=T(.09); return np.sin(2*np.pi*(f*np.exp(-t*30)+f*.7)*t)*np.exp(-t*48)      # peso da arma na mão
def poly(k): return modes(.08,(620*k,70,1),(1130*k,85,.7),(1890*k,110,.5),(2950*k,150,.3))+np.pad(tick(1.0)*.8,(0,int(.08*SR)))[:int(.08*SR)]      # carregador de plástico ou chapa oca
def rub(d,f0,f1,grain=60,rise=.5):    # peça correndo no trilho: chiado com aspereza irregular; rise: onde está o pico
    t=T(d); x=flt(rng.standard_normal(len(t)),[f0,f1],"band"); g=np.interp(t,np.arange(0,d+.02,1/grain),rng.uniform(.35,1,len(np.arange(0,d+.02,1/grain))))
    return x*g*np.interp(t/d,[0,rise,1],[.15,1,.1])
def cloth(d,k=1.0): y=pitch(leaf,k); y=flt(flt(y,[250,3400],"band"),2600,"low"); y=np.resize(y,int(d*SR)); return y*np.sin(np.pi*T(d)[:len(y)]/d)**.8
def beads(d,rate,f):               # BBs e elos soltos
    o=np.zeros(int(d*SR))
    for t in np.cumsum(rng.exponential(1/rate,int(d*rate*2))):
        q=modes(.012,(f*rng.uniform(.8,1.3),420,1),(f*1.9*rng.uniform(.9,1.1),600,.5)); i=int(t*SR)
        if i+len(q)<len(o): o[i:i+len(q)]+=q*rng.uniform(.2,1)
    return o

# comum: carregador entrando e saindo do bolso do colete. O velcro fica de fora: os porta-carregadores do boneco são abertos
save("bolso",mix(.42,(cloth(.40),0,1),(cloth(.16,1.4),.18,.5),(poly(.8),.20,.10)),.5)
# M4
save("m4_tira",mix(.24,(tick(1.2),0,.55),(clack(1.25,.05),.012,.45),(rub(.15,900,5200),.025,.28),(poly(1.0),.15,.22)),.8)
save("m4_poe",mix(.26,(rub(.07,1000,5000,90,.8),0,.26),(poly(.95),.07,.6),(lock(1.15),.072,.8),(body(120),.07,.45)))
save("m4_tapa",mix(.14,(body(150),0,.6),(poly(.85),.001,.7),(tick(.9),.004,.25)),.85)
save("m4_trava",mix(.30,(tick(1.3),0,.35),(clack(.95),.014,.9),(lock(.9),.034,1),(body(110),.034,.55),(ring(1.15),.036,.12)),1.15)
# SR-25: tudo maior e mais grave; alavanca de manejo com a mola do tubo
save("sr_tira",mix(.28,(tick(1.05),0,.5),(clack(1.05,.06),.014,.5),(rub(.17,700,4300),.03,.30),(poly(.78),.18,.26)),.85)
save("sr_poe",mix(.28,(rub(.07,800,4200,90,.8),0,.26),(poly(.75),.07,.65),(lock(.95),.073,.8),(body(95),.07,.55)))
save("sr_puxa",mix(.32,(tick(1.1),0,.45),(rub(.21,900,4600,75,.7),.015,.42),(ring(.75,.2),.05,.07),(clack(.85),.215,.75)))
save("sr_solta",mix(.32,(rub(.035,1200,6000,90),0,.25),(clack(.8),.026,.9),(lock(.78),.036,1),(body(90),.034,.65),(ring(.9),.038,.14)),1.15)
# M249: tampa de aço estampado, caixa com munição, fita
save("saw_abre",mix(.46,(clack(1.15,.06),0,.65),(rub(.28,500,2600,34),.03,.20),(modes(.22,(690,9,1),(1040,12,.5)),.05,.05),(tin(1,1.5),.31,.55),(clack(.75),.315,.5)),.95)
save("saw_tira",mix(.38,(clack(.95,.07),0,.6),(rub(.20,500,3000,45),.03,.30),(beads(.34,70,3300),.02,.30),(tin(0,1.25),.10,.3)),.85)
save("saw_poe",mix(.40,(rub(.07,500,2800,60,.8),0,.28),(tin(2,.95),.07,.6),(lock(.72,.16),.075,.85),(body(78),.07,.8),(beads(.26,85,3000),.08,.28)),1.1)
save("saw_fita",mix(.60,(beads(.55,60,3700),0,.8),*[(tick(rng.uniform(.9,1.3)),.05+.075*i+rng.uniform(0,.02),rng.uniform(.25,.5)) for i in range(6)],(tin(1,1.9),.44,.3)),.65)
save("saw_fecha",mix(.34,(tin(2,.85),0,.7),(clack(.7),.002,.8),(lock(.8),.022,.8),(body(82),.002,.9)),1.2)
save("saw_puxa",mix(.38,(tick(.9),0,.4),(rub(.27,600,3400,42,.7),.012,.5),(ring(.6,.2),.06,.08),(clack(.66,.12),.285,.9),(body(85),.285,.5)),1.05)
save("saw_solta",mix(.26,(rub(.06,700,3600,60),0,.3),(clack(.85),.06,.7),(body(95),.06,.4)),.8)
# M24: ferrolho em dois tempos, com a mola do pistão sendo comprimida
save("m24_abre",mix(.46,(clack(1.35,.06),.03,.55),(rub(.20,900,4200,46,.75),.13,.40),(ring(.55,.22),.16,.10),(clack(.82),.32,1),(body(105),.32,.4)))
save("m24_tira",mix(.22,(tick(1.35),0,.6),(rub(.10,1100,5400),.012,.28),(poly(1.25),.09,.3)),.7)
save("m24_poe",mix(.22,(rub(.06,1100,5200,90,.8),0,.24),(poly(1.2),.06,.55),(lock(1.35,.08),.062,.8),(body(130),.06,.3)),.85)
save("m24_fecha",mix(.44,(rub(.20,1100,5000,46,.6),0,.34),(lock(.95),.205,.85),(clack(1.4,.06),.33,.6),(body(105),.205,.35)))
# pistola a gás: carregador de zinco, pesado; ferrolho leve
save("gbb_tira",mix(.20,(tick(1.5),0,.7),(rub(.12,1500,7000),.012,.32),(ring(1.5,.1),.02,.06)),.75)
save("gbb_chao",mix(.36,(body(95),0,.9),(modes(.10,(1450,55,1),(2380,70,.6),(3900,90,.4)),0,.35),(body(120),.13,.35),(modes(.07,(1560,70,1),(2500,85,.6)),.13,.14),(cloth(.12,1.5),.01,.20)),.6)
save("gbb_poe",mix(.24,(rub(.06,1400,6500,90,.8),0,.26),(lock(1.45),.06,.9),(modes(.06,(1500,75,1),(2450,95,.6)),.06,.30),(body(140),.06,.4)),.95)
save("gbb_puxa",mix(.22,(rub(.11,1500,7000,95,.7),0,.45),(clack(1.35,.07),.118,.8),(ring(1.4,.1),.03,.06)),.9)
save("gbb_solta",mix(.24,(rub(.02,1800,7500,95),0,.2),(clack(1.2),.014,.8),(lock(1.25),.022,1),(body(135),.022,.4),(ring(1.45),.024,.14)),1.1)
