// Transporte da sala com código. Fala o protocolo do PeerServer (github.com/peers/peerjs-server)
// só para os navegadores trocarem oferta e resposta; depois os dados vão direto por WebRTC.
// Por par: canal "r" (confiável, em ordem) e canal "f" (rápido, pode perder pacote).
(() => {
  const BROKER = () => window.AIRSOFT_BROKER || 'wss://0.peerjs.com/peerjs';
  const ICE = [
    { urls: 'stun:stun.l.google.com:19302' },
    { urls: ['turn:eu-0.turn.peerjs.com:3478', 'turn:us-0.turn.peerjs.com:3478'], username: 'peerjs', credential: 'peerjsp' },
  ];
  const rnd = () => Math.random().toString(36).slice(2, 12);
  const roomId = c => 'airsoftsim-' + c.toLowerCase();
  let ws = null, beat = 0, role = '', gen = 0, timer = 0, retry = 0;
  const peers = new Map();
  const net = { on: null, host, join, send, close, busy: () => role !== '' };
  const emit = (k, p = '', d = '') => { try { net.on && net.on(k, p, d); } catch (e) { console.error(e); } };

  function broker(id, token, onOpen) {
    const my = gen;
    let opened = false;
    try { ws = new WebSocket(`${BROKER()}?key=peerjs&id=${id}&token=${token}&version=1.5.5`); }
    catch (e) { return emit('error', '', 'Este lugar não permite conexões. Abra o arquivo AirsoftSim.html direto no navegador.'); }
    const sock = ws;
    sock.onmessage = e => {
      if (my !== gen) return;
      let m; try { m = JSON.parse(e.data); } catch { return; }
      if (m.type === 'OPEN') { opened = true; retry = 0; onOpen(); }
      else if (m.type === 'ID-TAKEN') emit('error', '', 'Esse código já está em uso. Crie a sala de novo.');
      else if (m.type === 'ERROR') emit('error', '', 'O serviço de salas recusou a conexão.');
      else if (m.type === 'EXPIRE') { if (role === 'client') emit('error', '', 'Sala não encontrada. Confira o código e se quem criou ainda está com o jogo aberto.'); }
      else if (m.type === 'OFFER' && role === 'host') answer(m.src, m.payload);
      else if (m.type === 'ANSWER') { const p = peers.get(m.src); p && p.pc.setRemoteDescription(m.payload.sdp).then(() => flush(p)).catch(console.error); }
      else if (m.type === 'CANDIDATE') { const p = peers.get(m.src); if (p) { p.pc.remoteDescription ? p.pc.addIceCandidate(m.payload.candidate).catch(() => {}) : p.wait.push(m.payload.candidate); } }
    };
    sock.onclose = () => {
      if (my !== gen) return;
      if (!opened && retry === 0) emit('error', '', 'Não consegui falar com o serviço de salas. Confira a internet ou tente em alguns minutos.');
      else if (role === 'host') { retry = Math.min(retry + 1, 6); setTimeout(() => my === gen && broker(id, token, onOpen), 1500 * retry); }  // a sala continua aceitando gente
    };
    clearInterval(beat);
    beat = setInterval(() => sig({ type: 'HEARTBEAT' }), 5000);
  }
  const sig = m => { if (ws && ws.readyState === 1) ws.send(JSON.stringify(m)); };
  const flush = p => { p.wait.splice(0).forEach(c => p.pc.addIceCandidate(c).catch(() => {})); };

  function peer(id, name) {
    const pc = new RTCPeerConnection({ iceServers: ICE });
    const p = { id, name, pc, r: null, f: null, wait: [], up: false, dead: false, lost: 0 };
    peers.set(id, p);
    pc.onicecandidate = e => e.candidate && sig({ type: 'CANDIDATE', dst: id, payload: { candidate: e.candidate, type: 'data' } });
    pc.onconnectionstatechange = () => {
      clearTimeout(p.lost);
      if (pc.connectionState === 'failed') drop(p);
      if (pc.connectionState === 'disconnected') p.lost = setTimeout(() => drop(p), 8000);
    };
    return p;
  }
  function drop(p) {
    if (p.dead) return;
    p.dead = true; clearTimeout(p.lost); peers.delete(p.id);
    try { p.pc.close(); } catch {}
    if (p.up) emit('close', p.name);
    else if (role === 'client') emit('error', '', 'As duas redes não conseguiram se conectar direto. Tente outra rede (4G ou outro Wi-Fi).');
  }
  function wire(p, ch) {
    p[ch.label] = ch;
    ch.onopen = () => { if (!p.up && p.r && p.f && p.r.readyState === 'open' && p.f.readyState === 'open') { p.up = true; clearTimeout(timer); emit('open', p.name); } };
    ch.onmessage = e => { const d = e.data; if (typeof d === 'string' && d[0] === 'V') voice.relay(p, d); else emit('msg', p.name, d); };
    ch.onclose = () => drop(p);
  }
  async function answer(src, o) {
    if (peers.has(src) || !o || !o.sdp || peers.size > 14) return;
    const p = peer(src, src);
    p.pc.ondatachannel = e => wire(p, e.channel);
    try {
      await p.pc.setRemoteDescription(o.sdp); flush(p);
      await p.pc.setLocalDescription(await p.pc.createAnswer());
      sig({ type: 'ANSWER', dst: src, payload: { sdp: p.pc.localDescription, type: 'data' } });
    } catch (e) { console.error(e); drop(p); }
  }
  function host(code) { reset(); role = 'host'; broker(roomId(code), rnd(), () => emit('ready')); }
  function join(code) {
    reset(); role = 'client';
    const my = gen, dst = roomId(code);
    broker('airsoftsim-p-' + rnd(), rnd(), async () => {
      if (peers.size) return;
      const p = peer(dst, 'host');
      wire(p, p.pc.createDataChannel('r'));
      wire(p, p.pc.createDataChannel('f', { ordered: false, maxRetransmits: 0 }));
      await p.pc.setLocalDescription(await p.pc.createOffer());
      sig({ type: 'OFFER', dst, payload: { sdp: p.pc.localDescription, type: 'data', connectionId: 'dc_' + rnd(), label: 'airsoftsim' } });
    });
    timer = setTimeout(() => my === gen && emit('error', '', 'A conexão demorou demais. Confira o código ou tente outra rede.'), 25000);
  }
  function send(to, s, reliable) {
    for (const p of peers.values()) if (p.name === to && p.up) {
      const c = reliable ? p.r : p.f;
      if (c.readyState === 'open' && (reliable || c.bufferedAmount < 60000)) c.send(s);
    }
  }
  function close() { voice.stop(); reset(); }
  function reset() {
    gen++; role = ''; retry = 0; clearInterval(beat); clearTimeout(timer);
    for (const p of [...peers.values()]) { p.dead = true; clearTimeout(p.lost); try { p.pc.close(); } catch {} }
    peers.clear();
    if (ws) { try { ws.close(); } catch {} ws = null; }
  }

  // ---- voz por proximidade: microfone sempre aberto; cada par de jogadores tem sua conexão de
  // áudio, combinada pelo canal de dados que já existe (quem hospeda repassa os recados).
  const voice = (() => {
    const NEAR = 2.5, FAR = 45;               // m: volume cheio até NEAR, silêncio em FAR
    let mic = null, ctx = null, me = '', meter = null, buf = null, asking = null, here = [0, 0, 0];
    const link = new Map();
    async function start() {
      if (mic && mic.getAudioTracks().some(t => t.readyState === 'live')) return true;
      if (asking) return asking;
      asking = (async () => {
        if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) return false;
        try { mic = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } }); }
        catch (e) { console.warn('mic', e.name); return false; }
        ctx = ctx || new (window.AudioContext || window.webkitAudioContext)();
        ctx.resume().catch(() => {});
        meter = ctx.createAnalyser(); meter.fftSize = 512; buf = new Float32Array(512);
        ctx.createMediaStreamSource(mic).connect(meter);
        mic.getAudioTracks()[0].onended = () => { if (role) emit('error', '', 'O microfone foi desligado. Ele precisa ficar aberto para jogar em sala.'); };
        return true;
      })();
      const ok = await asking; asking = null; return ok;
    }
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
      const pc = new RTCPeerConnection({ iceServers: ICE });
      const l = { pc, wait: [], gain: null, pan: null, an: null, tag: null, at: null };
      link.set(id, l);
      mic && mic.getTracks().forEach(t => pc.addTrack(t, mic));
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
        const src = ctx.createMediaStreamSource(st); src.connect(l.an); src.connect(l.low); l.low.connect(l.pan); l.pan.connect(l.gain); l.gain.connect(ctx.destination);
        spot(l);
      };
      return l;
    }
    function cut(id) { const l = link.get(id); if (!l) return; link.delete(id); try { l.pc.close(); } catch {} try { l.gain && l.gain.disconnect(); l.tag && (l.tag.srcObject = null); } catch {} }
    async function offer(id) { const l = make(id); try { await l.pc.setLocalDescription(await l.pc.createOffer()); out(id, { s: l.pc.localDescription }); } catch (e) { console.error(e); } }
    async function signal(id, d) {
      if (!mic || !d) return;
      let l = link.get(id);
      try {
        if (d.s && d.s.type === 'offer') {
          cut(id); l = make(id);
          await l.pc.setRemoteDescription(d.s); l.wait.splice(0).forEach(c => l.pc.addIceCandidate(c).catch(() => {}));
          await l.pc.setLocalDescription(await l.pc.createAnswer()); out(id, { s: l.pc.localDescription });
        } else if (d.s && l) { await l.pc.setRemoteDescription(d.s); l.wait.splice(0).forEach(c => l.pc.addIceCandidate(c).catch(() => {})); }
        else if (d.c && l) l.pc.remoteDescription ? await l.pc.addIceCandidate(d.c).catch(() => {}) : l.wait.push(d.c);
      } catch (e) { console.error(e); }
    }
    const want = new Set();
    function people(id, list) {                                  // quem deve ouvir quem: todos com todos
      me = id; want.clear(); list.split(',').forEach(p => p && p !== me && want.add(p));
      for (const p of [...link.keys()]) if (!want.has(p)) cut(p);
      if (mic) for (const p of want) if (!link.has(p) && me < p) offer(p);
    }
    const put = (o, k, x, y, z) => { const t = ctx.currentTime; if (o[k + 'X']) { o[k + 'X'].setTargetAtTime(x, t, .05); o[k + 'Y'].setTargetAtTime(y, t, .05); o[k + 'Z'].setTargetAtTime(z, t, .05); } };
    function spot(l) {
      if (!l.pan) return;
      const p = l.at || here, d = Math.hypot(p[0] - here[0], p[1] - here[1], p[2] - here[2]);
      if (l.pan.positionX) put(l.pan, 'position', ...p); else l.pan.setPosition(...p);
      // profundidade: 6 dB a menos a cada dobro da distância, some em FAR, e os agudos se perdem no caminho
      const near = Math.max(d, NEAR), g = Math.pow(NEAR / near, 1.0) * Math.max(0, Math.min(1, (FAR - d) / (FAR * .35)));
      l.gain.gain.setTargetAtTime(l.at ? g : 1, ctx.currentTime, .08);
      l.low.frequency.setTargetAtTime(l.at ? Math.max(900, 16000 * Math.pow(.93, Math.max(0, d - NEAR))) : 16000, ctx.currentTime, .08);
    }
    // s: "x,y,z,fx,fz;id,x,y,z;..." Sem posição (saguão) todos se ouvem de perto.
    function place(s) {
      if (!ctx) return '';
      const a = s.split(';'), h = a[0].split(',').map(Number), L = ctx.listener;
      here = h.length > 2 ? h.slice(0, 3) : [0, 0, 0];
      const fx = h.length > 4 ? h[3] : 0, fz = h.length > 4 ? h[4] : -1;
      if (L.positionX) { put(L, 'position', ...here); put(L, 'forward', fx, 0, fz); } else { L.setPosition(...here); L.setOrientation(fx, 0, fz, 0, 1, 0); }
      const at = new Map(a.slice(1).filter(Boolean).map(q => { const w = q.split(','); return [w[0], w.slice(1, 4).map(Number)]; }));
      let o = level(meter).toFixed(3);
      for (const [id, l] of link) { l.at = at.get(id) || null; spot(l); o += ';' + id + ',' + level(l.an).toFixed(3) + ',' + (l.gain ? l.gain.gain.value.toFixed(3) : -1) + ',' + l.pc.connectionState; }
      return o;
    }
    function stop() {
      for (const p of [...link.keys()]) cut(p);
      want.clear();
      if (mic) { mic.getTracks().forEach(t => { t.onended = null; t.stop(); }); mic = null; }
    }
    return { start, relay, people, place, stop };
  })();
  const gate = f => async code => {                               // sem microfone não há sala
    const my = ++gate.n;
    if (await voice.start()) { if (my === gate.n) f(code); }
    else emit('error', '', 'O microfone é obrigatório nas salas. Permita o uso no navegador e tente de novo. Se a permissão não aparecer, abra o arquivo AirsoftSim.html direto no Chrome.');
  };
  gate.n = 0;
  net.host = gate(host); net.join = gate(join);
  net.people = voice.people; net.place = voice.place;
  net.close = () => { gate.n++; close(); };
  addEventListener('pagehide', close);
  window.airsoftNet = net;
})();
