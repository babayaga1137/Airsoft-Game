#!/usr/bin/env python3
"""Sintetiza os gritos de "morto!" (síntese por formantes) em audio/morto_XX.wav.
Fonte glotal -> formantes variáveis -> irradiação. Cada linha de V é uma entonação.
Para usar gravações de verdade, troque os arquivos por WAV mono com o mesmo nome."""
import numpy as np, wave, os, sys
SR = 22050
# nome, f0 [(tempo relativo, Hz)...], duração do o1 (s), duração do o final (s), escala do trato, rouquidão, tremor
V = [
 ("seco",       [(0,190),(.35,250),(1,150)], .17,.16, 1.00,.10,.006),
 ("longo",      [(0,200),(.3,270),(.7,255),(1,170)], .20,.55, 1.00,.12,.010),
 ("bravo",      [(0,240),(.3,330),(1,200)], .15,.20, .98,.28,.012),
 ("cansado",    [(0,150),(.3,165),(1,95)], .26,.34, 1.03,.22,.012),
 ("subindo",    [(0,180),(.4,230),(1,330)], .17,.32, 1.00,.10,.008),
 ("grave",      [(0,115),(.35,150),(1,88)], .20,.26, 1.08,.14,.008),
 ("agudo",      [(0,290),(.35,410),(1,260)], .16,.30, .88,.10,.010),
 ("mulher",     [(0,250),(.3,350),(.7,330),(1,210)], .18,.38, .84,.08,.008),
 ("dois tons",  [(0,300),(.45,300),(.55,225),(1,220)], .20,.42, .97,.08,.006),
 ("rouco",      [(0,170),(.3,215),(1,140)], .19,.30, 1.02,.48,.030),
 ("esganiçado", [(0,220),(.4,300),(.6,430),(1,310)], .17,.40, .93,.16,.022),
 ("resmungo",   [(0,140),(.25,155),(1,105)], .13,.13, 1.02,.12,.006),
]
def synth(f0pts, d1, d2, scale, rough, jit, seed):
    rng = np.random.default_rng(seed)
    dm, dr, dc, db = .085, .050, .075, .028        # m, r, oclusão do t, soltura do t
    segs = [dm, d1, dr, dc, db, d2]
    e = np.concatenate([[0], np.cumsum(segs)]); T = e[-1] + .10
    n = int(T*SR); t = np.arange(n)/SR
    k = lambda pts: np.interp(t, [p[0] for p in pts], [p[1] for p in pts])
    loud = 1.0 if f0pts[1][1] > 160 else .8        # no grito o F1 sobe
    o1, o2 = 430+110*loud, 390+80*loud
    F = [k([(0,270),(e[1]-.01,280),(e[1]+.035,o1),(e[2]-.02,o1),(e[2]+.02,430),(e[3],330),(e[4],320),(e[5]+.04,o2),(T,o2-40)]),
         k([(0,950),(e[1]-.01,900),(e[1]+.04,830),(e[2]-.05,860),(e[2]+.02,1250),(e[3],1550),(e[5],1450),(e[5]+.07,880),(T,820)]),
         k([(0,2250),(e[1],2300),(e[2]-.05,2450),(e[2]+.02,1950),(e[3],2350),(e[5],2600),(T,2450)]),
         np.full(n,3300.), np.full(n,3950.)]
    F = [f/scale for f in F]
    B = [k([(0,90),(e[1],80),(T,95)]), np.full(n,95.), k([(0,220),(e[1],130),(T,140)]), np.full(n,190.), np.full(n,260.)]
    f0 = np.interp(np.clip(t/e[-1],0,1), [p[0] for p in f0pts], [p[1] for p in f0pts])
    sl = np.convolve(rng.standard_normal(n+2000), np.ones(400)/400,'same')[:n]*20
    f0 = f0*(1+jit*sl+.004*np.sin(2*np.pi*5.5*t))
    ph = np.cumsum(f0)/SR; fr = ph % 1
    oq = .52                                        # pulso de Rosenberg derivado: fecha rápido, som brilhante
    tp, tn = oq*.72, oq*.28
    g = np.where(fr<tp, .5*(1-np.cos(np.pi*fr/tp)), np.where(fr<tp+tn, np.cos(np.pi/2*(fr-tp)/tn), 0))
    cyc = ph.astype(int); shim = 1+rng.standard_normal(cyc.max()+2)*(.03+.45*rough**1.5)
    if rough > .2: shim[::2] *= 1-.55*rough       # subharmônico da voz rouca
    src = np.diff(g*shim[cyc], prepend=0)*SR/900
    noise = rng.standard_normal(n)
    av = k([(0,0),(.02,.35),(e[1]-.01,.42),(e[1]+.03,1),(e[2]-.01,.95),(e[2]+.015,.42),(e[2]+.035,.55),(e[3],.12),(e[3]+.012,0),(e[5]-.004,0),(e[5]+.02,.9),(e[5]+d2*.55,.8),(e[-1],.25),(e[-1]+.07,0),(T,0)])
    asp = av*(.05+.55*rough)*(.4+.6*(fr<oq)) + k([(0,0),(e[4]+.006,0),(e[4]+.012,.35),(e[5]+.02,.12),(e[5]+.06,0),(T,0)])
    x = src*av + noise*asp*.5
    y = x
    for f,b in zip(F,B):                            # cascata de ressonadores
        r = np.exp(-np.pi*b/SR); a2 = -r*r; a1 = 2*r*np.cos(2*np.pi*np.minimum(f,SR*.47)/SR); a0 = 1-a1-a2
        o = np.zeros(n); y1=y2=0.
        for i in range(n):
            v = a0[i]*y[i]+a1[i]*y1+a2[i]*y2; o[i]=v; y2=y1; y1=v
        y = o
    bw = k([(0,0),(e[4],0),(e[4]+.002,1),(e[4]+.010,.25),(e[5],0),(T,0)])
    hp = np.diff(noise, prepend=0); br = np.convolve(hp, np.sin(2*np.pi*3600/SR*np.arange(24))*np.hanning(24),'same')
    y = np.diff(y, prepend=0)*2.2
    y = y/np.max(np.abs(y)) + br*bw*.10
    y = np.tanh(y*1.9)                              # garganta forçada
    d = int(.031*SR); w = y.copy(); w[d:] += y[:-d]*.10; w[int(.077*SR):] += y[:-int(.077*SR)]*.06
    return w/np.max(np.abs(w))*.92
if __name__ == "__main__":
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
    for i,(nm,*a) in enumerate(V):
        y = synth(*a, seed=i+1)
        with wave.open(f"{out}/morto_{i+1:02d}.wav","wb") as w:
            w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y*32000).astype("<i2").tobytes())
        print(i+1, nm, "%.2f s"%(len(y)/SR))
