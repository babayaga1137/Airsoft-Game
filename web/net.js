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
  const net = { on: null, host, join, send, close };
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
    ch.onmessage = e => emit('msg', p.name, e.data);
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
  function host(code) { close(); role = 'host'; broker(roomId(code), rnd(), () => emit('ready')); }
  function join(code) {
    close(); role = 'client';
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
  function close() {
    gen++; role = ''; retry = 0; clearInterval(beat); clearTimeout(timer);
    for (const p of [...peers.values()]) { p.dead = true; clearTimeout(p.lost); try { p.pc.close(); } catch {} }
    peers.clear();
    if (ws) { try { ws.close(); } catch {} ws = null; }
  }
  addEventListener('pagehide', close);
  window.airsoftNet = net;
})();
