// Transporte da sala com código. Fala o protocolo do PeerServer (github.com/peers/peerjs-server)
// só para os navegadores trocarem oferta e resposta; depois os dados vão direto por WebRTC.
// Por par: canal "r" (confiável, em ordem) e canal "f" (rápido, pode perder pacote).
(() => {
  const BROKER = () => window.AIRSOFT_BROKER || 'wss://0.peerjs.com/peerjs';
  const ICE = [
    { urls: ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'] },
  ];
  // Os servidores de retransmissão (TURN) gratuitos do PeerJS foram desativados. Quem precisar informa um próprio na tela inicial.
  const relayCfg = () => { try { const t = JSON.parse(localStorage.getItem('airsoft-turn')); return t && t.urls && t.urls.length ? t : null; } catch { return null; } };
  const iceNow = () => { const t = relayCfg(); return t ? [...ICE, t] : ICE; };
  const REV = 'revisão 85 (01/01)';
  // Só quando a página vem do servidor próprio (servidor/): se as redes não se ligam direto, o jogo passa por ele.
  const RELAY = () => !!window.AIRSOFT_RELAY;
  const rnd = () => Math.random().toString(36).slice(2, 12);
  // O serviço de salas derruba, sem explicar, quem manda recado fora do formato do PeerJS 1.5:
  // OFFER exige serialization e connectionId; ANSWER e CANDIDATE exigem connectionId.
  const roomId = c => 'airsoftsim-' + c.toLowerCase();
  let ws = null, beat = 0, role = '', gen = 0, timer = 0, retry = 0;
  const peers = new Map();
  const net = { on: null, paste: false, host, join, send, close, busy: () => role !== '' };
  // Ctrl+V na tela da sala. A Godot cancela toda tecla que recebe, e aí o navegador não entrega o que foi
  // copiado; por isso o atalho não chega a ela enquanto net.paste estiver ligado (Cmd+V no Mac).
  addEventListener('keydown', e => {
    if (net.paste && ((e.ctrlKey || e.metaKey) && !e.altKey && e.key.toLowerCase() === 'v' || e.shiftKey && e.key === 'Insert')) e.stopImmediatePropagation();
  }, true);
  addEventListener('paste', e => {
    if (!net.paste || !e.clipboardData) return;
    e.preventDefault(); emit('paste', '', e.clipboardData.getData('text').slice(0, 500));
  });
  // Etapa atual em uma linha no alto da tela; quando falha, fica com os detalhes para copiar.
  let bar = null, stage = '', hide = 0;
  function step(t, bad) {
    stage = t || stage; clearTimeout(hide);
    if (!t) { bar && bar.remove(); bar = null; return; }
    if (!bar) {
      bar = document.createElement('div'); bar.id = 'etapa';
      bar.style.cssText = 'position:fixed;top:0;left:50%;transform:translateX(-50%);z-index:9;max-width:min(94vw,680px);box-sizing:border-box;padding:8px 14px;background:#0b0e11;color:#e8eef3;font:14px/1.45 system-ui,sans-serif;border-radius:0 0 6px 6px;user-select:text;-webkit-user-select:text';
      document.body.append(bar);
    }
    bar.textContent = t;
    if (bad) {
      const d = document.createElement('div'), b = document.createElement('button'), x = document.createElement('button');
      d.textContent = bad; d.style.cssText = 'margin:6px 0;font-size:12px;opacity:.75;overflow-wrap:anywhere';
      for (const k of [b, x]) k.style.cssText = 'font:inherit;padding:6px 12px;margin-right:8px;border:0;border-radius:5px;background:#2b343c;color:#fff';
      b.textContent = 'Copiar detalhes'; b.onclick = () => navigator.clipboard.writeText(t + ' ' + bad).then(() => { b.textContent = 'Copiado'; }, () => { b.textContent = 'Selecione o texto e copie'; });
      x.textContent = 'Fechar'; x.onclick = () => step('');
      bar.append(d, b, x);
    }
  }
  const kinds = sdp => [...new Set([...String(sdp || '').matchAll(/ typ (\w+)/g)].map(m => m[1]))].join('+') || 'nenhum';
  const browserName = () => (navigator.userAgent.match(/(Firefox|Edg|OPR|Chrome|Version)\/\d+/) || ['?'])[0];
  // Só tipos de rota, nunca endereços: host = rede local, srflx = internet direta, relay = retransmissão.
  const detail = p => [REV, browserName(), 'parou em: ' + (stage || '-'), p ? 'rotas daqui ' + kinds(p.pc.localDescription && p.pc.localDescription.sdp) + ', do outro lado ' + ([...p.seen].join('+') || kinds(p.pc.remoteDescription && p.pc.remoteDescription.sdp)) + ', ICE ' + p.pc.iceConnectionState : '', p && p.relay ? 'pelo servidor' : relayCfg() ? 'com retransmissão' : 'sem retransmissão'].filter(Boolean).join(' | ');
  const lose = (why, p) => { const d = detail(p); emit('error', '', why); step(why, d); };
  const emit = (k, p = '', d = '') => { try { net.on && net.on(k, p, d); } catch (e) { console.error(e); } };

  function broker(id, token, onOpen) {
    const my = gen;
    let opened = false;
    try { ws = new WebSocket(`${BROKER()}?key=peerjs&id=${id}&token=${token}&version=1.5.5`); }
    catch (e) { return lose('Este lugar não permite conexões. Abra o arquivo AirsoftSim.html direto no navegador.'); }
    const sock = ws;
    sock.onmessage = e => {
      if (my !== gen) return;
      let m; try { m = JSON.parse(e.data); } catch { return; }
      if (m.type === 'OPEN') { opened = true; retry = 0; if (stage.startsWith('A sala saiu')) step(''); Promise.resolve(onOpen()).catch(e => { console.error(e); my === gen && lose('O navegador não conseguiu iniciar a conexão: ' + (e && e.message || e)); }); }
      else if (m.type === 'ID-TAKEN') lose('Esse código já está em uso. Crie a sala de novo.');
      else if (m.type === 'ERROR') lose('O serviço de salas recusou a conexão.');
      else if (m.type === 'EXPIRE') { if (role === 'client') lose('Sala não encontrada. Confira o código e se quem criou ainda está com o jogo aberto.'); }
      else if (m.type === 'OFFER' && role === 'host') answer(m.src, m.payload);
      else if (m.type === 'RELAY') relayed(m);
      else if (m.type === 'LEAVE') { const p = peers.get(m.src); if (p && p.relay) drop(p); }
      else if (m.type === 'ANSWER') { const p = peers.get(m.src); if (p) { p.heard = true; step('Entrando, etapa 4 de 4: ligando os dois computadores...'); if (RELAY()) p.plan = setTimeout(() => startRelay(p), 7000); } p && p.pc.setRemoteDescription(m.payload.sdp).then(() => flush(p)).catch(console.error); }
      else if (m.type === 'CANDIDATE') { const p = peers.get(m.src); if (p) { const c = m.payload.candidate, y = / typ (\w+)/.exec(c && c.candidate || ''); y && p.seen.add(y[1]); p.pc.remoteDescription ? p.pc.addIceCandidate(m.payload.candidate).catch(() => {}) : p.wait.push(m.payload.candidate); } }
    };
    sock.onclose = () => {
      if (my !== gen) return;
      for (const p of [...peers.values()]) if (p.relay) drop(p);      // o caminho pelo servidor caiu junto
      if (my !== gen) return;
      if (!opened && retry === 0) lose('Não consegui falar com o serviço de salas. Confira a internet ou tente em alguns minutos.');
      else if (role === 'client') { const p = [...peers.values()][0]; if (!p || !p.heard) lose('O serviço de salas encerrou a conexão antes de achar quem criou a sala. Tente de novo.', p); }
      else if (role === 'host') { if (!peers.size) step('A sala saiu do ar por um instante. Religando...'); retry = Math.min(retry + 1, 6); setTimeout(() => my === gen && broker(id, token, onOpen), 1500 * retry); }  // a sala continua aceitando gente
    };
    clearInterval(beat);
    beat = setInterval(() => sig({ type: 'HEARTBEAT' }), 5000);
  }
  const sig = m => { if (ws && ws.readyState === 1) ws.send(JSON.stringify(m)); };
  const flush = p => { p.wait.splice(0).forEach(c => p.pc.addIceCandidate(c).catch(() => {})); };

  function peer(id, name, cid) {
    const pc = new RTCPeerConnection({ iceServers: iceNow() });
    const p = { id, name, pc, cid: cid || 'dc_' + rnd(), r: null, f: null, wait: [], seen: new Set(), heard: false, talked: false, relay: false, plan: 0, up: false, dead: false, lost: 0 };
    peers.set(id, p);
    pc.onicecandidate = e => e.candidate && sig({ type: 'CANDIDATE', dst: id, payload: { candidate: e.candidate, type: 'data', connectionId: p.cid } });
    pc.onconnectionstatechange = () => {
      clearTimeout(p.lost);
      if (p.relay) return;
      if (pc.connectionState === 'failed') drop(p);
      if (pc.connectionState === 'disconnected') p.lost = setTimeout(() => drop(p), 8000);
    };
    return p;
  }
  function drop(p) {
    if (p.dead) return;
    if (role === 'client' && RELAY() && p.heard && !p.up && !p.relay) return startRelay(p);
    p.dead = true; clearTimeout(p.lost); clearTimeout(p.plan); peers.delete(p.id);
    try { p.pc.close(); } catch {}
    if (p.up) emit('close', p.name);
    else if (role === 'client') lose('As duas redes não conseguiram se ligar direto. Tentem outra rede (4G) ou informem um servidor de retransmissão na tela inicial.', p);
    else if (role === 'host' && !RELAY()) step('Alguém tentou entrar, mas as duas redes não conseguiram se ligar direto. Tentem outra rede (4G) ou informem um servidor de retransmissão na tela inicial.', detail(p));
  }
  function ready(p) {
    if (p.up || p.dead) return;
    p.up = true; clearTimeout(timer); clearTimeout(p.plan);
    if (role === 'client') {
      step('Ligado. Esperando a resposta de quem criou a sala...');
      const my = gen;
      timer = setTimeout(() => my === gen && !p.talked && lose('A ligação abriu, mas o jogo de quem criou a sala não respondeu. Ele precisa estar com a janela do jogo visível.', p), 12000);
    } else { step(p.relay ? 'Um jogador entrou na sala, pelo servidor.' : 'Um jogador entrou na sala.'); hide = setTimeout(() => step(''), 4000); }
    emit('open', p.name);
  }
  function take(p, d) {
    if (!p.talked) { p.talked = true; if (role === 'client') { clearTimeout(timer); step(''); } }
    if (typeof d === 'string' && d[0] === 'V') voice.relay(p, d); else emit('msg', p.name, d);
  }
  function wire(p, ch) {
    p[ch.label] = ch;
    ch.onopen = () => { if (!p.relay && p.r && p.f && p.r.readyState === 'open' && p.f.readyState === 'open') ready(p); };
    ch.onmessage = e => { if (!p.relay) take(p, e.data); };
    ch.onclose = () => { if (!p.relay) drop(p); };
  }
  // Troca os dois canais WebRTC por canais que passam pelo servidor. Quem entra pede (ch "s") e quem criou confirma.
  function viaServer(p) {
    p.relay = true; clearTimeout(p.lost); clearTimeout(p.plan);
    for (const k of ['r', 'f']) p[k] = { label: k, get readyState() { return ws && ws.readyState === 1 && !p.dead ? 'open' : 'closed'; }, get bufferedAmount() { return ws ? ws.bufferedAmount : 0; }, send: d => sig({ type: 'RELAY', dst: p.id, ch: k, d }) };
    try { p.pc.close(); } catch {}
  }
  function startRelay(p) {
    if (p.up || p.dead || p.relay) return;
    step('Entrando: as redes não se ligaram direto. Passando pelo servidor...');
    viaServer(p);
    sig({ type: 'RELAY', dst: p.id, ch: 's', d: p.cid });
  }
  function relayed(m) {
    let p = peers.get(m.src);
    if (m.ch === 's') {
      if (role === 'client') { if (p && p.relay) ready(p); return; }
      if (!p) { if (peers.size > 14) return; p = peer(m.src, m.src, m.d); }
      if (!p.relay) viaServer(p);
      sig({ type: 'RELAY', dst: p.id, ch: 's', d: p.cid });
      ready(p);
    } else if (p && p.relay) take(p, m.d);
  }
  async function answer(src, o) {
    if (peers.has(src) || !o || !o.sdp || peers.size > 14) return;
    const p = peer(src, src, o.connectionId);
    step('Um jogador está entrando: ligando os dois computadores...');
    p.pc.ondatachannel = e => wire(p, e.channel);
    try {
      await p.pc.setRemoteDescription(o.sdp); flush(p);
      await p.pc.setLocalDescription(await p.pc.createAnswer());
      sig({ type: 'ANSWER', dst: src, payload: { sdp: p.pc.localDescription, type: 'data', connectionId: p.cid } });
    } catch (e) { console.error(e); drop(p); }
  }
  function host(code) { reset(); role = 'host'; step('Criando a sala: falando com o serviço de salas...'); broker(roomId(code), rnd(), () => { if (stage.startsWith('Criando')) step(''); emit('ready'); }); }
  function join(code) {
    reset(); role = 'client';
    const my = gen, dst = roomId(code);
    step('Entrando, etapa 2 de 4: falando com o serviço de salas...');
    broker('airsoftsim-p-' + rnd(), rnd(), async () => {
      if (peers.size) return;
      step('Entrando, etapa 3 de 4: procurando quem criou a sala...');
      const p = peer(dst, 'host');
      wire(p, p.pc.createDataChannel('r'));
      wire(p, p.pc.createDataChannel('f', { ordered: false, maxRetransmits: 0 }));
      await p.pc.setLocalDescription(await p.pc.createOffer());
      sig({ type: 'OFFER', dst, payload: { sdp: p.pc.localDescription, type: 'data', connectionId: p.cid, label: 'airsoftsim', reliable: true, serialization: 'raw' } });
    });
    timer = setTimeout(() => {
      if (my !== gen) return;
      const p = peers.get(dst);
      lose(!p ? 'O serviço de salas não respondeu. Confira a internet ou tente outra rede.' : !p.heard ? 'Quem criou a sala não respondeu. Confira o código e se o jogo dele está aberto na sala.'
        : 'As duas redes não conseguiram se ligar direto. Tentem outra rede (4G) ou informem um servidor de retransmissão na tela inicial.', p);
    }, 25000);
  }
  function send(to, s, reliable) {
    for (const p of peers.values()) if (p.name === to && !p.dead) {                       // a resposta não espera o segundo canal abrir
      const c = reliable ? p.r : p.f;
      if (c && c.readyState === 'open' && (reliable || c.bufferedAmount < 60000)) c.send(s);
    }
  }
  function close() { voice.stop(); reset(); step(''); }
  function reset() {
    gen++; role = ''; retry = 0; clearInterval(beat); clearTimeout(timer);
    for (const p of [...peers.values()]) { p.dead = true; clearTimeout(p.lost); clearTimeout(p.plan); try { p.pc.close(); } catch {} }
    peers.clear();
    if (ws) { try { ws.close(); } catch {} ws = null; }
  }

  // ---- voz por proximidade: o microfone é opcional (sem ele a pessoa joga e só ouve) e, se permitido, fica sempre aberto; cada par de jogadores tem sua conexão de
  // áudio, combinada pelo canal de dados que já existe (quem hospeda repassa os recados).
  const voice = (() => {
    const NEAR = 2.5, FAR = 45;               // m: volume cheio até NEAR, silêncio em FAR
    const WAIT = 8000;                        // ms: quanto a entrada na sala espera a resposta do pedido de microfone
    let mic = null, ctx = null, me = '', meter = null, buf = null, asking = null, wanted = false, here = [0, 0, 0], som = null;   // som: web/som.js, com os mesmos ouvidos e a mesma saída dos sons do jogo
    const link = new Map();
    const track = () => mic && mic.getAudioTracks().find(t => t.readyState === 'live') || null;
    const wake = () => { window.airsoftSom.wake(); };
    // Nunca impede de entrar: volta assim que houver resposta ou em WAIT. Se a permissão vier depois, a voz entra na sala já aberta.
    async function start() {
      wanted = true;
      if (!ctx) try { som = window.airsoftSom.get(); ctx = som.ctx; buf = new Float32Array(512); } catch (e) { console.warn('voz', e); }
      wake();
      if (!ctx || track()) return;
      asking = asking || ask().finally(() => { asking = null; });
      let t = 0;
      await Promise.race([asking, new Promise(ok => { t = setTimeout(ok, WAIT); })]);
      clearTimeout(t);
    }
    async function ask() {
      let got;
      try { got = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } }); }
      catch (e) { console.warn('mic', e && e.name); return; }
      if (!wanted) return got.getTracks().forEach(t => t.stop());                  // saiu da sala antes de responder
      mic = got;
      meter = ctx.createAnalyser(); meter.fftSize = 512;
      ctx.createMediaStreamSource(mic).connect(meter);
      const own = mic;
      own.getAudioTracks()[0].onended = () => { if (mic === own) { mic = null; meter = null; speak(); } };   // desligou o microfone: continua na sala, só ouvindo
      wake(); speak();
    }
    const speak = () => { for (const l of link.values()) if (l.tx) l.tx.sender.replaceTrack(track()).catch(() => {}); };
    const level = a => { if (!a) return 0; a.getFloatTimeDomainData(buf); let s = 0; for (const x of buf) s += x * x; return Math.sqrt(s / buf.length); };
    const out = (to, d) => {
      const m = 'V' + JSON.stringify({ from: me, to, d });
      for (const p of peers.values()) if (p.up && (role === 'client' || p.name === to) && p.r.readyState === 'open') return p.r.send(m);
    };
    function relay(p, raw) {
      let m; try { m = JSON.parse(raw.slice(1)); } catch { return; }
      if (role === 'host') m.from = p.name;                      // ninguém fala em nome de outro
      if (m.to === me) return signal(m.from, m.d);
      if (role === 'host') for (const q of peers.values()) if (q.up && q.name === m.to && q.r.readyState === 'open') q.r.send('V' + JSON.stringify(m));
    }
    function make(id) {
      const pc = new RTCPeerConnection({ iceServers: iceNow() });
      const l = { pc, wait: [], gain: null, pan: null, an: null, tag: null, at: null, tx: null };
      link.set(id, l);
      pc.onicecandidate = e => e.candidate && out(id, { c: e.candidate });
      pc.onconnectionstatechange = () => {
        if (pc.connectionState === 'failed' && link.get(id) === l) { cut(id); if (me < id) setTimeout(() => { if (role && !link.has(id) && want.has(id)) offer(id); }, 1500); }
      };
      pc.ontrack = e => {
        const st = e.streams[0] || new MediaStream([e.track]);
        l.tag = new Audio(); l.tag.muted = true; l.tag.srcObject = st; l.tag.play().catch(() => {});   // o Chrome só entrega o áudio remoto se um elemento o tocar
        l.pan = ctx.createPanner(); l.pan.panningModel = 'HRTF'; l.pan.rolloffFactor = 0;        // só direção; a distância é calculada em spot()
        l.low = ctx.createBiquadFilter(); l.low.type = 'lowpass'; l.low.frequency.value = 16000;
        l.gain = ctx.createGain(); l.an = ctx.createAnalyser(); l.an.fftSize = 512;
        const src = ctx.createMediaStreamSource(st); src.connect(l.an); src.connect(l.low); l.low.connect(l.pan); l.pan.connect(l.gain); l.gain.connect(som.voice);
        l.wet = ctx.createGain(); l.wet.gain.value = 0; src.connect(l.wet); l.wet.connect(som.voiceWet);     // eco da mata
        spot(l);
      };
      return l;
    }
    function cut(id) { const l = link.get(id); if (!l) return; link.delete(id); try { l.pc.close(); } catch {} try { l.gain && l.gain.disconnect(); l.wet && l.wet.disconnect(); l.tag && (l.tag.srcObject = null); } catch {} }
    async function offer(id) { const l = make(id); try { l.tx = l.pc.addTransceiver('audio', { direction: 'sendrecv' }); await l.tx.sender.replaceTrack(track()); await l.pc.setLocalDescription(await l.pc.createOffer()); out(id, { s: l.pc.localDescription }); } catch (e) { console.error(e); } }
    async function signal(id, d) {
      if (!ctx || !d) return;
      let l = link.get(id);
      try {
        if (d.s && d.s.type === 'offer') {
          cut(id); l = make(id);
          await l.pc.setRemoteDescription(d.s); l.wait.splice(0).forEach(c => l.pc.addIceCandidate(c).catch(() => {}));
          l.tx = l.pc.getTransceivers()[0] || null;                                 // sempre nos dois sentidos, para o microfone poder entrar depois
          if (l.tx) { l.tx.direction = 'sendrecv'; await l.tx.sender.replaceTrack(track()); }
          await l.pc.setLocalDescription(await l.pc.createAnswer()); out(id, { s: l.pc.localDescription });
        } else if (d.s && l) { await l.pc.setRemoteDescription(d.s); l.wait.splice(0).forEach(c => l.pc.addIceCandidate(c).catch(() => {})); }
        else if (d.c && l) l.pc.remoteDescription ? await l.pc.addIceCandidate(d.c).catch(() => {}) : l.wait.push(d.c);
      } catch (e) { console.error(e); }
    }
    const want = new Set();
    function people(id, list) {                                  // quem deve ouvir quem: todos com todos
      me = id; want.clear(); list.split(',').forEach(p => p && p !== me && want.add(p));
      for (const p of [...link.keys()]) if (!want.has(p)) cut(p);
      if (ctx) for (const p of want) if (!link.has(p) && me < p) offer(p);
    }
    const put = (o, k, x, y, z) => { const t = ctx.currentTime; if (o[k + 'X']) { o[k + 'X'].setTargetAtTime(x, t, .05); o[k + 'Y'].setTargetAtTime(y, t, .05); o[k + 'Z'].setTargetAtTime(z, t, .05); } };
    function spot(l) {
      if (!l.pan) return;
      const p = l.at || here, d = Math.hypot(p[0] - here[0], p[1] - here[1], p[2] - here[2]);
      if (l.pan.positionX) put(l.pan, 'position', ...p); else l.pan.setPosition(...p);
      // profundidade: 6 dB a menos a cada dobro da distância, some em FAR, e os agudos se perdem no caminho
      const near = Math.max(d, NEAR), fade = Math.max(0, Math.min(1, (FAR - d) / (FAR * .35))), g = NEAR / near * fade;
      l.wet.gain.setTargetAtTime(l.at ? .126 * Math.pow(NEAR / near, 1 / 3) * fade : 0, ctx.currentTime, .08);     // o eco cai menos que a voz direta: é o que dá a distância
      l.gain.gain.setTargetAtTime(l.at ? g : 1, ctx.currentTime, .08);
      l.low.frequency.setTargetAtTime(l.at ? window.airsoftSom.cut(d) : 16000, ctx.currentTime, .08);
    }
    // s: "ouvinte;id,x,y,z;..." Sem posição (saguão) todos se ouvem de perto.
    function place(s) {
      if (!ctx) return '-1';
      const a = s.split(';');
      here = som.here();                                             // os ouvidos são atualizados a cada quadro por scripts/sfx.gd
      const at = new Map(a.slice(1).filter(Boolean).map(q => { const w = q.split(','); return [w[0], w.slice(1, 4).map(Number)]; }));
      let o = track() ? level(meter).toFixed(3) : '-1';              // -1: o jogo esconde o aviso "Microfone aberto"
      for (const [id, l] of link) { l.at = at.get(id) || null; spot(l); o += ';' + id + ',' + level(l.an).toFixed(3) + ',' + (l.gain ? l.gain.gain.value.toFixed(3) : -1) + ',' + l.pc.connectionState; }
      return o;
    }
    function stop() {
      for (const p of [...link.keys()]) cut(p);
      want.clear(); wanted = false;
      if (mic) { mic.getTracks().forEach(t => { t.onended = null; t.stop(); }); mic = null; meter = null; }
    }
    return { start, relay, people, place, stop };
  })();
  const gate = f => async code => {                               // o microfone é opcional: com ou sem ele, a sala abre
    const my = ++gate.n;
    step((f === host ? 'Criando a sala' : 'Entrando, etapa 1 de 4') + ': responda ao pedido de microfone (opcional, espera até 8 s)...');
    try { await voice.start(); } catch (e) { console.warn('voz', e); }
    if (my === gate.n) f(code);
  };
  gate.n = 0;
  net.host = gate(host); net.join = gate(join);
  net.people = voice.people; net.place = voice.place;
  net.close = () => { gate.n++; close(); };
  addEventListener('pagehide', close);
  window.airsoftNet = net;
  // Tela inicial: revisão do arquivo e servidor de retransmissão (opcional), com teste antes de jogar.
  {
    const st = document.getElementById('st'), box = document.createElement('details'), sm = document.createElement('summary'), msg = document.createElement('p');
    box.style.cssText = 'font-size:14px;max-width:460px;margin:auto'; sm.textContent = 'Conexão entre redes diferentes (opcional)'; sm.style.cursor = 'pointer';
    const info = document.createElement('p'); info.style.margin = '8px 0';
    info.textContent = 'Preencha só se a sala não ligar entre duas redes. Use os dados de um servidor TURN seu. Em geral basta um dos dois lados preencher. Ficam guardados neste navegador, sem criptografia.';
    const f = {}; box.append(sm, info);
    for (const [k, t] of [['urls', 'Endereços, separados por vírgula (turn:...)'], ['username', 'Usuário do servidor'], ['credential', 'Senha do servidor']]) {
      const i = f[k] = document.createElement('input'); i.id = 'turn-' + k; i.placeholder = t; i.setAttribute('aria-label', t); i.autocomplete = 'off'; i.spellcheck = false; if (k === 'credential') i.type = 'password';
      i.style.cssText = 'display:block;width:100%;box-sizing:border-box;margin:6px 0;padding:9px;font:inherit;border:1px solid #46525c;border-radius:5px;background:#0f1316;color:#fff'; box.append(i);
    }
    const old = relayCfg(); if (old) { f.urls.value = old.urls.join(', '); f.username.value = old.username; f.credential.value = old.credential; box.open = true; }
    const b = document.createElement('button'); b.textContent = 'Guardar e testar'; b.id = 'turn-ok'; msg.style.margin = '8px 0'; msg.id = 'turn-msg';
    b.onclick = async () => {
      const urls = f.urls.value.split(/[\s,;]+/).filter(Boolean).map(u => /^turns?:/i.test(u) ? u : 'turn:' + u);
      try {
        if (!urls.length) { localStorage.removeItem('airsoft-turn'); msg.textContent = 'Retransmissão desligada.'; return; }
        const cfg = { urls, username: f.username.value.trim(), credential: f.credential.value.trim() };
        msg.textContent = 'Testando...';
        const pc = new RTCPeerConnection({ iceServers: [cfg], iceTransportPolicy: 'relay' });
        const ok = await new Promise(done => {
          pc.onicecandidate = e => { if (e.candidate && / typ relay/.test(e.candidate.candidate)) done(true); };
          setTimeout(() => done(false), 10000);
          pc.createDataChannel('t'); pc.createOffer().then(o => pc.setLocalDescription(o)).catch(() => done(false));
        });
        pc.close(); localStorage.setItem('airsoft-turn', JSON.stringify(cfg));
        msg.textContent = ok ? 'Funcionou e está guardado. Pode jogar.' : 'Guardado, mas o servidor não respondeu com esses dados. Confira endereço, usuário e senha.';
      } catch (e) { msg.textContent = 'Não aceito pelo navegador: ' + (e && e.message || e); }
    };
    const v = document.createElement('p'); v.textContent = REV; v.style.cssText = 'font-size:12px;opacity:.6';
    box.append(b, msg); st && st.append(box, v);
  }
})();
