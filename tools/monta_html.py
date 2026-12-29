"""Junta a exportação Web do Godot e web/som.js e web/net.js em uma página só.
Uso, na pasta do projeto:
  godot --headless --path . --import
  godot --headless --path . --export-release Navegador /tmp/web/index.html
  python3 tools/monta_html.py /tmp/web servidor/AirsoftSim.html"""
import gzip,base64,json,sys
from pathlib import Path
if len(sys.argv)!=3: sys.exit(__doc__)
w=sys.argv[1].rstrip('/')+'/'
rd=lambda f,m='rb':open(w+f,m).read()
gz=lambda f:base64.b64encode(gzip.compress(rd(f),9,mtime=0)).decode()
size={"index.pck":len(rd('index.pck')),"index.wasm":len(rd('index.wasm'))}
js=rd('index.js').decode().replace('</script','<\\/script')
work={f:rd(f).decode() for f in ['index.audio.worklet.js','index.audio.position.worklet.js']}
netjs='\n'.join((Path(__file__).parent.parent/'web'/f).read_text(encoding='utf-8') for f in ['som.js','net.js']).replace('</script','<\\/script')
cfg={"args":[],"canvasResizePolicy":2,"executable":"index","fileSizes":size,"focusCanvas":True,"gdextensionLibs":[],"emscriptenPoolSize":8,"godotPoolSize":4}
html='''<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8"><title>AirsoftSim</title>
<meta name="claude:search" content="Jogo e simulador de airsoft em 3D com física realista de BBs: estande de tiro, partida na mata contra adversários e laboratório de balística com trajetória, gráficos e telemetria. Tema escuro em grafite, com ciano e laranja.">
<meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">
<style>html,body{margin:0;height:100%;background:#14181c;color:#d5dde4;font:16px/1.5 system-ui,sans-serif;overflow:hidden}
html,body,canvas{touch-action:none;-webkit-user-select:none;user-select:none;-webkit-touch-callout:none;overscroll-behavior:none}canvas{display:block;outline:none}#vira{position:fixed;inset:0;display:none;place-content:center;text-align:center;background:#14181c;padding:24px;font-size:20px}body.toque #vira{}@media (orientation:portrait){body.toque #vira{display:grid}}#st button{font:inherit;font-size:18px;padding:12px 22px;border:0;border-radius:6px;background:#c4601a;color:#fff}#st{position:fixed;inset:0;display:grid;place-content:center;gap:14px;text-align:center;background:#14181c;padding:20px}
#st b{font-size:34px;color:#22c3e6}#st p{margin:0;max-width:46ch}progress{width:260px;margin:auto;accent-color:#22c3e6}</style></head><body>
<canvas id="canvas" tabindex="0">Este navegador não mostra gráficos 3D.</canvas>
<div id="st"><b>AirsoftSim</b><progress id="pg" hidden></progress><p id="tx">Simulador de airsoft com física de BB.</p><button id="ir">Jogar</button></div>
<div id="vira">Vire o aparelho na horizontal para jogar.</div>
<script>{
// Celular e tablet têm pouca memória de vídeo: resolução limitada e modo leve. Cada queda dos gráficos reduz mais um nível.
const g=k=>{try{return +sessionStorage.getItem(k)||0}catch(e){return 0}},touch=matchMedia('(pointer: coarse)').matches||(navigator.maxTouchPoints>1&&/Mac|iP/.test(navigator.platform||''));
let lv=+(location.hash.match(/leve([0-9])/)||[])[1]||g('airsoft-leve');
window.airsoftTouch=touch;window.airsoftLight=touch||lv>0;window.airsoftLevel=lv;
if(touch)document.body.classList.add('toque');
// no computador, até 1,5x: em tela Retina a diferença quase não se vê e a memória cai à metade
const real=window.devicePixelRatio||1,k=window.airsoftLight?Math.min(real,[1280,1000,760][Math.min(lv,2)]/Math.max(screen.width,screen.height,innerWidth)):Math.min(real,1.5);
try{Object.defineProperty(window,'devicePixelRatio',{get:()=>k,configurable:true})}catch(e){}
document.addEventListener('gesturestart',e=>e.preventDefault());
}</script>
<script type="text/plain" id="d-index.pck">%s</script>
<script type="text/plain" id="d-index.wasm">%s</script>
<script>{
const work=%s, real=window.fetch.bind(window);
async function data(n){const e=document.getElementById('d-'+n),s=atob(e.textContent);e.remove();const u=new Uint8Array(s.length);for(let i=0;i<s.length;i++)u[i]=s.charCodeAt(i);
return new Response(new Blob([u]).stream().pipeThrough(new DecompressionStream('gzip')),{headers:{'Content-Type':n.endsWith('wasm')?'application/wasm':'application/octet-stream'}})}
window.fetch=(u,o)=>{const n=String(u&&u.url||u).split('/').pop();return n==='index.pck'||n==='index.wasm'?data(n):real(u,o)};
if(window.AudioWorklet){const add=AudioWorklet.prototype.addModule;AudioWorklet.prototype.addModule=function(u,o){const n=String(u).split('/').pop();return add.call(this,work[n]?(location.protocol==='file:'?'data:text/javascript;charset=utf-8,'+encodeURIComponent(work[n]):URL.createObjectURL(new Blob([work[n]],{type:'text/javascript'}))):u,o)}}
}</script>
<script>%s</script>
<script>%s</script>
<script>{
const cv=document.getElementById('canvas');
cv.addEventListener('pointerdown',()=>{if(window.airsoftActive&&!document.pointerLockElement&&cv.requestPointerLock){try{const r=cv.requestPointerLock();r&&r.catch&&r.catch(()=>{})}catch(e){}}});
cv.addEventListener('contextmenu',e=>e.preventDefault());
// Tela final com um motivo e um botão. Serve para queda dos gráficos e para jogo aberto em outro lugar.
let on=false,freed=false;
const over=(t,extra,lv)=>{const d=document.createElement('div');d.id='st';const h=document.createElement('b');h.textContent='AirsoftSim';const q=document.createElement('p');q.textContent=t;d.append(h,q);
const b=document.createElement('button');b.textContent=lv===undefined?'Jogar aqui':'Reabrir';b.onclick=()=>{try{location.hash='ja'+(lv?'-leve'+lv:'')}catch(x){}location.reload()};d.append(b);
if(extra){const e=document.createElement('p');e.style.cssText='font-size:12px;opacity:.6';e.textContent=extra;d.append(e)}document.getElementById('st')?.remove();document.body.append(d)};
cv.addEventListener('webglcontextlost',e=>{                  // vem antes do aviso do motor, que só pediria para recarregar
e.preventDefault();e.stopImmediatePropagation();on=false;if(freed)return;
const lv=Math.min(2,(window.airsoftLevel||0)+1);try{sessionStorage.setItem('airsoft-leve',lv)}catch(x){}
over('A placa de vídeo derrubou o jogo. Feche outras abas ou cópias do jogo abertas e reabra; ele volta com gráficos mais leves.','Detalhe: '+(e.statusMessage||'sem mensagem')+' | nível '+(window.airsoftLevel||0)+' | '+cv.width+'x'+cv.height+' | '+Math.round(performance.now()/1000)+' s | '+(window.airsoftGpu||''),lv)},true);
// Só um jogo ligado por vez: ao abrir outro, este devolve a memória de vídeo (menos quem está numa sala).
let bus=null;try{bus=new BroadcastChannel('airsoftsim');bus.onmessage=()=>{if(!on||window.airsoftNet&&window.airsoftNet.busy())return;freed=true;on=false;
try{cv.getContext('webgl2').getExtension('WEBGL_lose_context').loseContext()}catch(x){}over('O jogo foi aberto em outra janela.')}}catch(x){}
const st=document.getElementById('st'),tx=document.getElementById('tx'),pg=document.getElementById('pg');
const fail=e=>{console.error(e);pg.hidden=true;tx.textContent='Não consegui abrir o jogo neste navegador. Tente o Firefox ou o Chrome atualizado. Detalhe: '+(e&&e.message||e)};
const miss=Engine.getMissingFeatures({threads:false});
const go=()=>{document.getElementById('ir').remove();pg.hidden=false;tx.textContent='Preparando o simulador.';bus&&bus.postMessage(1);on=true;
new Engine(%s).startGame({onProgress:(a,b)=>{if(b>0){pg.max=b;pg.value=a}}}).then(()=>{st.remove();try{const g=cv.getContext('webgl2'),x=g.getExtension('WEBGL_debug_renderer_info');window.airsoftGpu=g.getParameter(x?x.UNMASKED_RENDERER_WEBGL:g.RENDERER)}catch(e){}},fail)};
if(miss.length){document.getElementById('ir').remove();fail(miss.join(', '))}
else if(/ja/.test(location.hash))go();else document.getElementById('ir').onclick=go;   // nada pesado liga antes do clique
}</script></body></html>'''
j=lambda o:json.dumps(o,ensure_ascii=False).replace('</','<\\/')
parts=html.split('%s')
out=parts[0]
for v,p in zip([gz('index.pck'),gz('index.wasm'),j(work),js,netjs,j(cfg)],parts[1:]): out+=v+p
Path(sys.argv[2]).write_text(out,encoding='utf-8');print(len(out)/2**20,'MiB')
