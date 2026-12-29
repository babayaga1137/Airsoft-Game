#!/usr/bin/env python3
"""Gera as estampas em camo/*.png. São aproximações por código (ruído com a paleta e o tipo de
mancha de cada padrão), não cópias da estampa original. 256 px = 0,55 m, sem emenda."""
import numpy as np, os
from PIL import Image
N=256
fy,fx=np.meshgrid(np.fft.fftfreq(N),np.fft.fftfreq(N),indexing='ij')
def noise(seed,size,ax=1.0,ay=1.0,rough=0.0):
    """ruído periódico; size = tamanho típico da mancha em px, ax/ay esticam"""
    r=np.random.default_rng(seed); w=np.fft.fft2(r.standard_normal((N,N)))
    q=np.hypot(fx*ay,fy*ax)*size
    f=np.exp(-(q*2.2)**2)
    if rough: f=f+rough*np.exp(-(q*.55)**2)
    x=np.real(np.fft.ifft2(w*f)); return (x-x.mean())/x.std()
def top(n,frac): return n>np.quantile(n,1-frac)
def rgb(h): h=h.lstrip('#'); return np.array([int(h[i:i+2],16) for i in(0,2,4)],float)
def lay(base,*ls):
    im=np.broadcast_to(rgb(base),(N,N,3)).copy()
    for c,m in ls: im[m]=rgb(c)
    return im
def pix(n,k):
    a=n.reshape(N//k,k,N//k,k).mean((1,3)); return np.kron(a,np.ones((k,k)))
def multicam(cols,s):
    cream,dbrown,tan,brown,dgreen,olive,pale=cols
    g=np.clip(noise(s,95,1,1.3)*.45+.5,0,1)[...,None]
    im=rgb(tan)*(1-g)+rgb(pale)*g
    h=np.clip(noise(s+1,70,.8,1.5)*.5+.35,0,1)[...,None]*.6; im=im*(1-h)+rgb(olive)*h
    m=top(noise(s+2,30,.55,1.5,.10),.20); im[m]=rgb(dgreen)*.75+im[m]*.25
    m=top(noise(s+3,26,.5,1.6,.12),.17); im[m]=rgb(brown)*.8+im[m]*.2
    im[top(noise(s+4,11,.35,1.7),.045)]=rgb(dbrown)
    im[top(noise(s+5,10,.35,1.7),.045)]=rgb(cream)
    return im
def flec(base,cols,fr,s,size=12):
    im=lay(base)
    for i,(c,f) in enumerate(zip(cols,fr)):
        im[top(noise(s+i,size,1,1,.5)+noise(s+40+i,60)*.55,f)]=rgb(c)
    return im
def wood(base,cols,fr,s,size=52,ax=.6,ay=1.3,rough=.16): return lay(base,*[(c,top(noise(s+i,size*(1-.18*i),ax,ay,rough),f)) for i,(c,f) in enumerate(zip(cols,fr))])
def digi(base,cols,fr,s,k=4,size=34,ax=.7,ay=1.3): return lay(base,*[(c,top(pix(noise(s+i,size*(1-.15*i),ax,ay,.45),k)+pix(noise(s+70+i,7),k)*.35,f)) for i,(c,f) in enumerate(zip(cols,fr))])
def hexes(a,b,line,s):
    im=lay(a); g=np.clip(noise(s,70)*.5+.5,0,1)[...,None]; im=im*(1-g)+rgb(b)*g
    y,x=np.mgrid[0:N,0:N].astype(float); p=N/8; q=N/10
    d=np.full((N,N),1e9); d2=d.copy()
    for i in range(-1,10):
        for j in range(-1,12):
            e=np.hypot((x-(i+.5*(j%2))*p),(y-j*q)*1.1); m=e<d; d2=np.where(m,d,np.minimum(d2,e)); d=np.where(m,e,d)
    edge=(d2-d)<(2.2+1.6*noise(s+1,40)); im[edge]=rgb(line)
    im*= (1-.22*(d/d.max()))[...,None]; return im
def solid(c):
    im=lay(c); return im*(1+.035*noise(5,3)[...,None])
P={
 "multicam":multicam(["B8A78B","48352F","967860","6F573F","5A613F","8C7D50","85755C"],10),
 "multicam_tropic":multicam(["8E8A5E","2E2C22","5D6440","4C4530","2F4630","56663A","6B7146"],20),
 "multicam_arid":multicam(["D6C6A6","6E5641","C2A880","9A7C5A","A08E66","B79C72","CDB48C"],30),
 "multicam_black":multicam(["55565A","0C0D0F","2A2B2E","1B1C1E","202225","34363A","3A3C40"],40),
 "multicam_alpine":multicam(["FFFFFF","8C8F90","E6E8E8","B9BCBA","C6CAC8","DADEDD","F1F3F3"],50),
 "m81":wood("9C8F6B",["4C5B3A","5B4632","1F1F1C"],[.52,.36,.15],60),
 "flecktarn":flec("77785A",["8B8C63","4A5A3B","5C4433","23261F"],[.20,.42,.17,.09],70),
 "tropentarn":flec("C3AE84",["9A7B52","6E7048"],[.24,.10],80,15),
 "marpat":digi("8A7E5C",["4F5A3C","5B4A36","22231F"],[.52,.27,.12],90),
 "marpat_deserto":digi("CDB78F",["B79B70","9A7B56","7A6148"],[.42,.22,.08],100),
 "cadpat":digi("6E7D4B",["3F5A36","5B4731","1F241D"],[.48,.22,.14],110),
 "aor1":digi("CBB694",["B39A74","8E7050","6A5140"],[.45,.22,.08],120,2,24),
 "aor2":digi("8F8E62",["55683C","6A5A3E","2E3426"],[.50,.24,.13],130,2,24),
 "ucp":digi("A9AB9A",["8C9284","C3BFAA"],[.40,.24],140),
 "emr":digi("6B7748",["47583A","6A5237","1E211C"],[.45,.20,.16],150,4,26),
 "m05":digi("7D8B56",["3E5B38","5B4B38","2A2D26"],[.50,.26,.16],160,8,44),
 "dpm":wood("A3946A",["55663C","6B4A30","1F1E1A"],[.46,.30,.17],170,40,.45,1.5,.22),
 "vegetato":wood("8E8A62",["4C5D3E","6A4A35","B3A67A"],[.45,.28,.12],180,34,.6,1.3,.30),
 "tigerstripe":wood("6F7A4B",["8F8A5E","4C5836","5C4632","191A17"],[.22,.42,.24,.26],190,34,.22,2.6,.06),
 "eb":wood("6E7A4A",["5C4A33","3B4A2E"],[.40,.24],200,48,.35,1.9,.10),
 "pencott":digi("8E8B5E",["6F7E46","4B5D35","5A4934","26291F"],[.52,.34,.17,.08],210,2,30,1,1),
 "atacs_fg":flec("7C7E5C",["8E8F68","5C6A47","4A4A35","686347"],[.35,.30,.14,.18],220,7),
 "kryptek":hexes("6E7350","8D845E","2F3326",230),
 "kryptek_typhon":hexes("2B2D30","3A3D41","0E0F11",240),
 "preto":solid("222326"),"verde_oliva":solid("535A38"),"ranger":solid("545747"),"tan":solid("B49A72"),"coyote":solid("7E6547"),"cinza":solid("6C7072"),
}
if __name__=="__main__":
    out=os.path.join(os.path.dirname(os.path.abspath(__file__)),"..","camo")
    for k,im in P.items():
        Image.fromarray(np.clip(im,0,255).astype(np.uint8)).quantize(64).save(f"{out}/{k}.png",optimize=True)
    from PIL import ImageDraw
    W=6; sh=Image.new("RGB",(W*200,((len(P)-1)//W+1)*200)); d=ImageDraw.Draw(sh)
    for i,(k,im) in enumerate(P.items()):
        x,y=i%W*200,i//W*200; sh.paste(Image.fromarray(np.clip(im,0,255).astype(np.uint8)).resize((196,196)),(x,y)); d.rectangle((x,y,x+110,y+13),fill=(0,0,0)); d.text((x+2,y+1),k,fill=(255,255,255))
    sh.save("/tmp/camos.png")
