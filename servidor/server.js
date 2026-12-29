// Servidor do AirsoftSim: entrega a página, junta os jogadores pelo código da sala e, quando as redes
// não se ligam direto, passa os dados do jogo. As salas ficam na memória: use uma instância só.
import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { createHash } from 'node:crypto';
import { WebSocketServer } from 'ws';

const PORT = +process.env.PORT || 8080;
const MAX_CONN = +process.env.MAX_CONN || 300;
const ID = /^airsoftsim-(p-)?[a-z0-9]{3,20}$/;                 // com "p-" é quem entra; sem, é a sala
const KINDS = new Set(['OFFER', 'ANSWER', 'CANDIDATE', 'RELAY']);
const WAIT_ROOM = 4000;                                        // ms: dá tempo de quem criou religar
const RATE = 1200, BYTES = 3e6;                                // por conexão, por segundo

const boot = "<script>window.AIRSOFT_BROKER=(location.protocol==='https:'?'wss://':'ws://')+location.host+'/peerjs';window.AIRSOFT_RELAY=true</script>";
const source = readFileSync(new URL('./AirsoftSim.html', import.meta.url), 'utf8');
if (!source.includes('<head>')) throw new Error('AirsoftSim.html sem <head>');
const page = Buffer.from(source.replace('<head>', () => '<head>' + boot));
const packed = gzipSync(page, { level: 6 });
const etag = '"' + createHash('sha256').update(page).digest('hex').slice(0, 20) + '"';

const http = createServer((req, res) => {
  const path = (req.url || '/').split('?')[0];
  res.setHeader('X-Content-Type-Options', 'nosniff');
  if (req.method !== 'GET' && req.method !== 'HEAD') return res.writeHead(405).end();
  if (path === '/saude') return res.writeHead(200, { 'Content-Type': 'text/plain' }).end('ok');
  if (path !== '/' && path !== '/index.html') return res.writeHead(404, { 'Content-Type': 'text/plain; charset=utf-8' }).end('Não encontrado');
  const head = { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-cache', ETag: etag, Vary: 'Accept-Encoding', 'Referrer-Policy': 'no-referrer', 'Permissions-Policy': 'microphone=(self), camera=(), geolocation=()' };
  if ((req.headers['if-none-match'] || '').includes(etag)) return res.writeHead(304, head).end();
  const gz = /\bgzip\b/.test(req.headers['accept-encoding'] || ''), body = gz ? packed : page;
  if (gz) head['Content-Encoding'] = 'gzip';
  head['Content-Length'] = body.length;
  res.writeHead(200, head).end(req.method === 'HEAD' ? undefined : body);
});

const clients = new Map();                                     // id -> conexão
const wss = new WebSocketServer({ noServer: true, maxPayload: 64 * 1024 });
http.on('upgrade', (req, sock, head) => {
  sock.on('error', () => {});
  const no = code => sock.end(`HTTP/1.1 ${code}\r\nConnection: close\r\n\r\n`);
  let url, from;
  try { url = new URL(req.url, 'http://x'); from = new URL(req.headers.origin).host; } catch { return no('403 Forbidden'); }
  if (url.pathname !== '/peerjs') return no('404 Not Found');
  if (from !== req.headers.host) return no('403 Forbidden');   // só a página deste servidor
  const id = url.searchParams.get('id') || '', token = url.searchParams.get('token') || '';
  if (!ID.test(id) || token.length < 4 || token.length > 40) return no('400 Bad Request');
  if (wss.clients.size >= MAX_CONN) return no('503 Service Unavailable');
  wss.handleUpgrade(req, sock, head, ws => enter(ws, id, token));
});

const send = (ws, m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
function enter(ws, id, token) {
  ws.on('error', () => {});
  const old = clients.get(id);
  if (old && old.token !== token) { send(ws, { type: 'ID-TAKEN' }); return ws.close(); }
  Object.assign(ws, { id, token, alive: true, links: new Set(), n: 0, bytes: 0, since: Date.now() });
  clients.set(id, ws);
  if (old) { gone(old); old.terminate(); }
  ws.on('pong', () => { ws.alive = true; });
  ws.on('message', (raw, binary) => {
    const now = Date.now();
    if (now - ws.since > 1000) { ws.since = now; ws.n = 0; ws.bytes = 0; }
    if (binary || ++ws.n > RATE || (ws.bytes += raw.length) > BYTES) return ws.close(1008);
    let m; try { m = JSON.parse(raw); } catch { return ws.close(1007); }
    if (!m || !KINDS.has(m.type) || typeof m.dst !== 'string') return;      // HEARTBEAT cai aqui
    if (!ID.test(m.dst) || m.dst.startsWith('airsoftsim-p-') === id.startsWith('airsoftsim-p-')) return;   // só entre sala e jogador
    const out = m.type === 'RELAY' ? { type: 'RELAY', src: id, ch: m.ch, d: m.d } : { type: m.type, src: id, payload: m.payload };
    pass(ws, m.dst, out);
  });
  ws.on('close', () => { gone(ws); if (clients.get(id) === ws) clients.delete(id); });
  send(ws, { type: 'OPEN' });
}
function pass(ws, dst, m) {
  const to = clients.get(dst);
  if (to) {
    // quem não consegue receber perde os pacotes rápidos, em vez de encher a memória do servidor
    if (m.type === 'RELAY') { if (to.bufferedAmount > 4e6) return to.terminate(); if (m.ch === 'f' && to.bufferedAmount > 2e5) return; ws.links.add(to); to.links.add(ws); }
    return send(to, m);
  }
  if (m.type === 'OFFER') setTimeout(() => { const t = clients.get(dst); t ? send(t, m) : send(ws, { type: 'EXPIRE', src: dst }); }, WAIT_ROOM);
}
function gone(ws) {                                            // avisa quem jogava com ele pelo servidor
  for (const o of ws.links) { o.links.delete(ws); send(o, { type: 'LEAVE', src: ws.id }); }
  ws.links.clear();
}
const pulse = setInterval(() => { for (const ws of wss.clients) { if (ws.alive === false) { ws.terminate(); continue; } ws.alive = false; ws.ping(); } }, 25000);

http.listen(PORT, '0.0.0.0', () => console.log(`AirsoftSim na porta ${PORT}`));
process.on('SIGTERM', () => { clearInterval(pulse); for (const ws of wss.clients) ws.close(1001); http.close(() => process.exit(0)); setTimeout(() => process.exit(0), 3000).unref(); });
