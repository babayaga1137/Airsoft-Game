// Som 3D da página: a Godot calcula nível, abafamento e atraso (scripts/sfx.gd); aqui o Web Audio dá a direção (HRTF),
// o eco da mata e o limitador. O áudio da Godot no navegador não aceita filtros nem eco (modo "Sample").
// A voz da sala (net.js) usa o mesmo contexto, os mesmos ouvidos e a mesma saída.
(() => {
  const OWN = .6;                               // m: mais perto que isso é som da própria pessoa, sem direção
  const amp = db => Math.pow(10, db / 20);
  function engine(ctx, light) {
    const MAX = light ? 8 : 20, bank = new Map(), spots = [];
    let live = 0, here = [0, 0, 0];
    // saída: tudo passa por um limitador, para um tiroteio não estourar
    const lim = ctx.createDynamicsCompressor(), out = ctx.createGain();
    lim.threshold.value = -12; lim.knee.value = 6; lim.ratio.value = 12; lim.attack.value = .002; lim.release.value = .12;
    out.gain.value = amp(-MAKEUP); lim.connect(out); out.connect(ctx.destination);
    const fx = ctx.createGain(), voice = ctx.createGain();
    fx.connect(lim); voice.connect(lim);
    // eco da mata: reflexos soltos nos troncos e uma cauda curta e abafada, diferente em cada ouvido. Energia total 1.
    const echo = to => { const c = ctx.createConvolver(), g = ctx.createGain(); c.normalize = false; c.buffer = forest(); g.connect(c); c.connect(to); return g; };
    let ir = null;
    function forest() {
      if (ir) return ir;
      const sr = ctx.sampleRate, n = Math.floor(sr * 1.1); ir = ctx.createBuffer(2, n, sr);
      let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647 * 2 - 1;
      for (let k = 0; k < 2; k++) {
        const d = ir.getChannelData(k); let y = 0, e = 0;
        for (let i = 0; i < n; i++) {
          const t = i / sr, a = t < .012 ? 0 : Math.exp(-t * 7.5) * Math.min(1, (t - .012) / .03);   // cai 60 dB em 0,9 s
          y += (rnd() - y) * (.12 + .5 * Math.exp(-t * 9)); d[i] = y * a;                             // os agudos morrem antes
        }
        for (let j = 0; j < 14; j++) { const t = .015 + .2 * Math.pow((rnd() + 1) / 2, 1.3), i = Math.floor(t * sr); for (let q = 0; q < 40; q++) d[i + q] += rnd() * .5 * Math.exp(-q / 12) * Math.exp(-t * 8); }
        for (const x of d) e += x * x;
        for (let i = 0; i < n; i++) d[i] /= Math.sqrt(e);
      }
      return ir;
    }
    const wet = echo(fx), voiceWet = echo(voice);
    const set = (o, x, y, z, smooth) => {
      if (o.positionX) [['positionX', x], ['positionY', y], ['positionZ', z]].forEach(([k, v]) => smooth ? o[k].setTargetAtTime(v, ctx.currentTime, .02) : o[k].value = v);
      else o.setPosition(x, y, z);
    };
    function load(id, rate, b64) {
      const s = atob(b64), n = s.length >> 1, b = ctx.createBuffer(1, n, rate), d = b.getChannelData(0);
      for (let i = 0; i < n; i++) d[i] = ((s.charCodeAt(2 * i) | s.charCodeAt(2 * i + 1) << 8) << 16 >> 16) / 32768;
      bank.set(id, b);
    }
    function ear(x, y, z, fx_, fy, fz, ux, uy, uz) {
      const L = ctx.listener, far = Math.hypot(x - here[0], y - here[1], z - here[2]) > 3; here = [x, y, z];
      set(L, x, y, z, !far);
      if (L.forwardX) { const v = [fx_, fy, fz, ux, uy, uz]; ['forwardX', 'forwardY', 'forwardZ', 'upX', 'upY', 'upZ'].forEach((k, i) => L[k].value = v[i]); }
      else L.setOrientation(fx_, fy, fz, ux, uy, uz);
      for (let i = spots.length - 1; i >= 0; i--) if (spots[i].end < ctx.currentTime) { spots[i].pan.disconnect(); spots.splice(i, 1); }
    }
    // Um ponto de emissão por réplica atirando: os tiros da mesma rajada dividem o cálculo de direção.
    function spot(x, y, z, cut, t, end, db) {
      let s = spots.find(q => q.end > t && Math.hypot(q.x - x, q.y - y, q.z - z) < 1.5);
      if (!s) {
        if (spots.length >= MAX) {                                  // cheio: o mais fraco dá lugar
          const w = spots.reduce((a, b) => a.db < b.db ? a : b);
          if (w.db > db) return null;
          w.pan.disconnect(); spots.splice(spots.indexOf(w), 1);
        }
        s = { low: ctx.createBiquadFilter(), pan: ctx.createPanner(), end: 0, db };
        s.low.type = 'lowpass'; s.low.Q.value = -3; s.low.frequency.value = cut;
        s.pan.panningModel = light ? 'equalpower' : 'HRTF'; s.pan.rolloffFactor = 0;     // só direção: a distância vem da Godot
        set(s.pan, x, y, z, false); s.low.connect(s.pan); s.pan.connect(fx); spots.push(s);
      } else { set(s.pan, x, y, z, true); s.low.frequency.setTargetAtTime(cut, ctx.currentTime, .02); }
      s.x = x; s.y = y; s.z = z; s.db = db; s.end = Math.max(s.end, end); return s;
    }
    // dry e back em dB (som direto e eco); cut em Hz; wait em s
    function play(id, x, y, z, dry, back, cut, wait, rate) {
      const b = bank.get(id); if (!b || ctx.state !== 'running' && !ctx.startRendering || live > 90) return;
      const t = ctx.currentTime + wait, end = t + b.duration / rate, src = ctx.createBufferSource(), g = ctx.createGain(), w = ctx.createGain();
      src.buffer = b; src.playbackRate.value = rate; g.gain.value = amp(dry); w.gain.value = amp(back);
      src.connect(g); src.connect(w); w.connect(wet);
      if (Math.hypot(x - here[0], y - here[1], z - here[2]) < OWN) g.connect(fx);
      else { const s = spot(x, y, z, Math.min(cut, ctx.sampleRate * .45), t, end + .05, dry); if (s) g.connect(s.low); }
      live++; src.onended = () => { live--; g.disconnect(); w.disconnect(); };
      src.start(t);
    }
    // chuva: 6 s de chiado com pingos soltos, em laço, diferente em cada ouvido; v é a amplitude (0 desliga), cut abafa sob teto
    let wetGround = null;
    function rain(v, cut) {
      if (!wetGround) {
        if (!v) return;
        const sr = ctx.sampleRate, n = sr * 6, b = ctx.createBuffer(2, n, sr), src = ctx.createBufferSource(), low = ctx.createBiquadFilter(), g = ctx.createGain();
        for (let k = 0; k < 2; k++) {
          const d = b.getChannelData(k); let y = 0, z = 0, e = 0;
          for (let i = 0; i < n; i++) { const x = Math.random() * 2 - 1; y += (x - y) * .45; z += (y - z) * .02; d[i] = y - z; }
          for (let j = 0; j < 900; j++) { const i = Math.floor(Math.random() * (n - 400)), a = .5 + Math.random() * 1.8, w = .12 + Math.random() * .35; for (let q = 0; q < 300; q++) d[i + q] += a * Math.sin(q * w) * Math.exp(-q / 45); }
          for (const x of d) e += x * x;
          e = Math.sqrt(e / n); for (let i = 0; i < n; i++) d[i] /= e;
        }
        src.buffer = b; src.loop = true; low.type = 'lowpass'; low.frequency.value = cut; g.gain.value = 0;
        src.connect(low); low.connect(g); g.connect(fx); src.start(); wetGround = { low, g };
      }
      wetGround.g.gain.setTargetAtTime(v, ctx.currentTime, .3); wetGround.low.frequency.setTargetAtTime(cut, ctx.currentTime, .15);
    }
    const vol = (a, b) => { fx.gain.setTargetAtTime(a, ctx.currentTime, .02); voice.gain.setTargetAtTime(b, ctx.currentTime, .02); };
    return { ctx, load, ear, play, vol, rain, voice, voiceWet, here: () => here, stat: () => [spots.length, live, lim.reduction, ctx.state].join(' ') };
  }
  // O compressor do navegador aumenta o volume sozinho (compensação prevista na especificação do Web Audio); este valor, medido, desfaz isso.
  const MAKEUP = 5.43;
  const cut = d => Math.max(700, 18000 * Math.exp(-d / 45));        // igual a Sfx.cut()
  let e = null, dead = false;
  const get = () => {
    if (!e && !dead) try { e = engine(new (window.AudioContext || window.webkitAudioContext)({ latencyHint: 'interactive' }), !!window.airsoftLight); } catch (x) { dead = true; console.warn('som', x); }
    return e;
  };
  const wake = () => { if (e && e.ctx.state !== 'running') e.ctx.resume().catch(() => {}); };
  for (const k of ['pointerdown', 'pointerup', 'keydown']) addEventListener(k, wake, true);      // o navegador só libera o som depois de um toque
  window.airsoftSom = {
    get, engine, cut, wake, ready: () => !!get(),
    load: (...a) => e.load(...a), ear: (...a) => e.ear(...a), play: (...a) => e.play(...a), vol: (...a) => e.vol(...a), rain: (...a) => e.rain(...a), stat: () => e ? e.stat() : 'desligado',
  };
})();
