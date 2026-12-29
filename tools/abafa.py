#!/usr/bin/env python3
"""Versão abafada de cada grito (audio/morto_XX_l.wav), usada quando quem grita está longe."""
import glob,os,wave,numpy as np
D=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","audio")
for f in sorted(glob.glob(D+"/morto_[0-9][0-9].wav")):
    w=wave.open(f); sr=w.getframerate(); x=np.frombuffer(w.readframes(w.getnframes()),"<i2").astype(float)/32768
    x=np.concatenate([x,np.zeros(int(.35*sr))]); F=np.fft.rfftfreq(len(x),1/sr)
    y=np.fft.irfft(np.fft.rfft(x)/(1+(F/1100)**2)/(1+(120/np.maximum(F,1))**2),len(x))      # mata absorve os agudos
    for t,g in ((.09,.30),(.16,.20),(.25,.12)): k=int(t*sr); y[k:]+=y[:-k]*g                 # reflexões ao longe
    y*=np.sqrt((x**2).mean()/(y**2).mean()); y=np.tanh(y); sr2=12000; t=np.arange(int(len(y)*sr2/sr))*sr/sr2; y=np.interp(t,np.arange(len(y)),y)
    o=wave.open(f[:-4]+"_l.wav","wb"); o.setnchannels(1); o.setsampwidth(2); o.setframerate(sr2); o.writeframes((np.clip(y,-1,1)*32000).astype("<i2").tobytes()); o.close()
