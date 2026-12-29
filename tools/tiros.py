#!/usr/bin/env python3
"""Monta os sons das réplicas em audio/ a partir de gravações reais (tools/fontes/, ver CREDITOS.md).
AEG: motor + estalo do pistão na cabeça do cilindro. Sniper: mola solta, pistão, ressonância metálica, sem motor.
Precisa de ffmpeg, numpy e scipy."""
import os,subprocess,numpy as np,scipy.signal as S,wave
R=os.path.dirname(os.path.abspath(__file__)); OUT=R+"/../audio"; SR=32000; rng=np.random.default_rng(3)
def src(f): return np.frombuffer(subprocess.run(["ffmpeg","-loglevel","error","-i",f"{R}/fontes/{f}","-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True,check=True).stdout,"<f4").astype(float)
def flt(y,f,k): return S.sosfilt(S.butter(2,f,k,fs=SR,output="sos"),y)
def pitch(y,k): n=int(len(y)/k); return np.interp(np.arange(n)*k,np.arange(len(y)),y)
def fade(y,a=.002,b=.03): y=y.copy(); n,m=int(a*SR),int(b*SR); y[:n]*=np.linspace(0,1,n); y[-m:]*=np.linspace(1,0,m)**1.5; return y
def cut(y,a,b): return y[int(a*SR):int(b*SR)].copy()
def mix(n,*p):
    o=np.zeros(int(n*SR))
    for y,t,g in p: i=int(t*SR); m=min(len(y),len(o)-i); o[i:i+m]+=y[:m]*g
    return o
def far(x):                       # de longe: sem agudos, com reflexo da mata
    x=np.concatenate([x,np.zeros(int(.22*SR))]); F=np.fft.rfftfreq(len(x),1/SR); y=np.fft.irfft(np.fft.rfft(x)/(1+(F/1300)**2)/(1+(150/np.maximum(F,1))**2),len(x))
    for t,g in((.06,.35),(.11,.22),(.17,.12)): k=int(t*SR); y[k:]+=y[:-k]*g
    return y
def save(n,y,lv=.92,longe=True):
    for tag,z in((("",y),("_l",far(y))) if longe else (("",y),)):
        z=z/np.abs(z).max()*lv
        if tag: z=np.tanh(z*np.sqrt((y**2).mean()/np.abs(y).max()**2/(z**2).mean())*1.3)*.9
        with wave.open(f"{OUT}/{n}{tag}.wav","wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((np.clip(z,-1,1)*32000).astype("<i2").tobytes())
w=src("440708_wrim.mp3"); c=src("387482_cosmicembers.mp3"); b=src("545958_cloud10.mp3")
slap=[]                            # os três estalos, achados pelo pico
e=np.convolve(flt(w,1500,"high")**2,np.ones(int(.002*SR)),"same"); pk,_=S.find_peaks(e,height=e.max()*.12,distance=int(.06*SR))
for p in pk[:3]: slap.append(w[p-int(.016*SR):p+int(.062*SR)])
motor=cut(w,.20,.27); stop=cut(w,.415,.64)      # motor em carga; motor parando
def aeg(i,k,low,tail,body):
    s=slap[i%len(slap)]; y=mix(.30,(fade(s,.001,.012),.0,1.0),(fade(stop,.012,.12),.060,tail))
    y=pitch(y,k); y=y+low*flt(y,[140,650],"band")                       # caixa de ar do receptor
    t=np.arange(len(y))/SR; th=np.sin(2*np.pi*(150*np.exp(-t*18)+70)*t)*np.exp(-t*55)*body*np.abs(y).max()
    y+=np.concatenate([np.zeros(int(.015*SR/k)),th])[:len(y)]; y=np.tanh(y/np.abs(y).max()*2.4); return fade(y,.001,.05)
for i in range(3):
    save(f"tiro_assault_{i+1}",aeg(i,1.0+.015*(i-1),.7,1.3,.22))         # M4: seco, motor audível
    save(f"tiro_dmr_{i+1}",aeg(i,.84+.012*(i-1),1.5,1.0,.42))            # SR-25: cilindro e mola maiores, mais grave
    y=aeg(i,.92+.015*(i-1),1.2,1.1,.34); save(f"tiro_support_{i+1}",fade(y[:int(.20*SR)],.001,.06))   # M249: caixa grande, tiros encostados
y=pitch(mix(.30,(fade(motor,.004,.01),0,1.2),(fade(slap[1],.001,.01),.045,.55),(fade(stop,.01,.12),.11,1.7)),1.16); save("vazio_aeg",flt(y,700,"high"),.6,False)
p=int(np.argmax(np.abs(c)>.3)); crack=c[p-int(.004*SR):p+int(.22*SR)]
for i in range(3):
    k=.60+.02*i; a=pitch(crack,k); a=a*np.exp(-np.maximum(0,np.arange(len(a))/SR-.006)*20); t=np.arange(int(.42*SR))/SR
    ring=sum(np.sin(2*np.pi*f*(1+.02*np.exp(-t*30))*t+rng.random()*6)*np.exp(-t*d)*g for f,d,g in((212,17,.5),(431,15,.42),(873,20,.30),(1490,26,.16),(2380,34,.08)))   # mola longa vibrando
    ring*=1+.35*np.sin(2*np.pi*31*t); ring*=np.clip(t/.006,0,1)
    thud=np.sin(2*np.pi*(120*np.exp(-t*22)+62)*t)*np.exp(-t*34)
    air=flt(rng.standard_normal(len(t)),[500,3800],"band")*np.exp(-t*60)*np.clip(t/.002,0,1)
    n=lambda q:q/np.abs(q).max()
    y=mix(.46,(n(fade(pitch(slap[i],.7),.001,.02)),.004,.55),(n(flt(a,5200,"low")),.010,.95),(n(thud),.012,.62),(n(air),.013,.30),(n(ring),.016,.30))
    save(f"tiro_sniper_{i+1}",fade(np.tanh(y*1.2),.001,.08))
# ferrolho: levanta, puxa comprimindo a mola, empurra, tranca (acompanha a animação de 2 s)
a1=cut(b,.79,.90); a2=cut(b,.98,1.12); n=lambda q:q/np.abs(q).max()
def rub(d,f0,f1): t=np.arange(int(d*SR))/SR; x=flt(rng.standard_normal(len(t)),[f0,f1],"band"); return n(x*np.sin(np.pi*t/d)**.7*(1+.5*np.sign(np.sin(2*np.pi*46*t))))
save("ferrolho",mix(1.62,(n(fade(pitch(a1,1.35),.002,.03)),.10,.42),(rub(.34,900,4200),.25,.13),(n(fade(pitch(a1,.82),.002,.03)),.57,1.0),(rub(.30,1100,5000),.86,.10),(n(fade(pitch(a2,.95),.002,.04)),1.14,.85),(n(fade(pitch(a2,1.4),.002,.03)),1.36,.40)),.8,False)
