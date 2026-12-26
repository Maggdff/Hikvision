/* Lucky Fruit: independent procedural SFX and same-origin Tropical Wave loop. */
(() => {
  'use strict';
  const win = window, key = 'lucky-fruit.audio.muted', musicKey = 'lucky-fruit.music.muted';
  const track = 'audio/tropical-wave.mp3';
  const duckPhases = new Set(['spinning','countdown','reveal','result','win','miss']);
  let ctx, bus, out, noise, ready = false, muted = false, sequence = 0;
  let musicOut, musicBuffer, musicLoading, musicSource;
  let musicMuted = false, musicArmed = false, musicDucked = false, pageAway = false, playPaused = false;
  let musicOffset = 0, musicStartedAt = 0;
  const active = new Set(), last = Object.create(null);
  try { muted = win.localStorage.getItem(key) === '1'; } catch (_) {}
  try { musicMuted = win.localStorage.getItem(musicKey) === '1'; } catch (_) {}
  const family = ['select','commit','tick','reveal','win','miss'];
  const stagger = {select:.055, commit:.28, tick:.055, reveal:.55, win:.7, miss:.45};
  function init() {
    const AC = win.AudioContext || win.webkitAudioContext;
    if (!AC) return false;
    ctx = new AC({latencyHint:'interactive'});
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -16; comp.knee.value = 12; comp.ratio.value = 4;
    comp.attack.value = .004; comp.release.value = .13;
    bus = ctx.createGain();
    out = ctx.createGain(); out.gain.value = muted ? 0 : .72;
    bus.connect(comp); comp.connect(out); out.connect(ctx.destination);
    musicOut = ctx.createGain();
    musicOut.gain.value = 0;
    musicOut.connect(ctx.destination);
    const onState = () => { if (ctx.state === 'running') startMusic(); };
    if (ctx.addEventListener) ctx.addEventListener('statechange',onState);
    else ctx.onstatechange = onState;
    const len = Math.ceil(ctx.sampleRate * .23);
    noise = ctx.createBuffer(1,len,ctx.sampleRate);
    const samples = noise.getChannelData(0); let n=546367;
    for (let i=0;i<len;i++) { n=(Math.imul(n,1664525)+1013904223)>>>0; samples[i]=n/2147483648-1; }
    return true;
  }
  const hidden = () => playPaused || pageAway || Boolean(win.document?.hidden);
  const wantsMusic = () => musicArmed && !musicMuted && !hidden();
  function applyMusicGain() {
    if (!musicOut || !ctx) return;
    const t=ctx.currentTime, g=musicOut.gain;
    const volume=wantsMusic()?(musicDucked?.055:.19):0;
    g.cancelScheduledValues(t);
    g.setTargetAtTime(volume,t,volume===0?.025:musicDucked?.035:.11);
  }
  function startMusic() {
    if (!ctx || ctx.state !== 'running' || !wantsMusic() || !musicBuffer || musicSource) return;
    let src;
    try {
      src = ctx.createBufferSource();
      src.buffer = musicBuffer; src.loop = true;
      // The prepared track's seam is already at the decoded buffer boundary.
      src.connect(musicOut);
      musicStartedAt=ctx.currentTime;
      musicOffset %= musicBuffer.duration;
      if (!Number.isFinite(musicOffset) || musicOffset<0) musicOffset=0;
      musicSource=src;
      src.onended=()=>{
        if(musicSource===src)musicSource=null;
        try { src.disconnect(); } catch (_) {}
      };
      src.start(0,musicOffset);
      applyMusicGain();
    } catch (_) {
      if (musicSource===src) musicSource=null;
      try { src?.disconnect(); } catch (_) {}
    }
  }
  function stopMusicWhileAway() {
    applyMusicGain();
    if (!musicSource) return;
    const src=musicSource;
    musicSource=null;
    if (musicBuffer?.duration>0) {
      musicOffset=(musicOffset+Math.max(0,ctx.currentTime-musicStartedAt))%musicBuffer.duration;
    }
    try { src.stop(); } catch (_) {}
    try { src.disconnect(); } catch (_) {}
  }
  function loadMusic() {
    if (!ctx || !wantsMusic()) return;
    if (musicBuffer) { startMusic(); return; }
    if (musicLoading || typeof win.fetch!=='function') return;
    const ac=ctx;
    musicLoading=(async()=>{
      const response=await win.fetch(track,{mode:'same-origin',credentials:'same-origin',redirect:'error'});
      if (!response.ok) throw new Error('Track unavailable');
      const data=await response.arrayBuffer();
      const decoded=await new Promise((resolve,reject)=>{
        // Older iOS Web Audio exposes callbacks only.
        const promise=ac.decodeAudioData(data,resolve,reject);
        if (promise?.then) promise.then(resolve,reject);
      });
      if (ctx===ac && decoded?.duration>0) { musicBuffer=decoded; startMusic(); }
    })().catch(()=>{}).finally(()=>{musicLoading=null;});
  }
  function setMusicMuted(value) {
    musicMuted=Boolean(value);
    try { win.localStorage.setItem(musicKey,musicMuted?'1':'0'); } catch (_) {}
    applyMusicGain();
    if (!musicMuted) startMusic();
    return musicMuted;
  }
  function setMusicPhase(value) {
    const duck=duckPhases.has(value);
    if (duck!==musicDucked) { musicDucked=duck; applyMusicGain(); }
  }
  function resumeContext() {
    if (ctx.state==='running') { startMusic(); return; }
    const p=ctx.resume();
    if (p?.then) p.then(startMusic,()=>{});
  }
  // Call from a trusted interaction. Non-game timers never create, load or
  // unlock audio. {music:false} keeps selection/SFX gestures SFX-only.
  function unlock({music=true}={}) {
    try {
      if (win.navigator?.userActivation?.isActive === false) return false;
      if (music && !musicMuted) musicArmed=true;
      if (muted && !wantsMusic()) return false;
      if (!ctx && !init()) return false;
      ready = true;
      resumeContext();
      loadMusic();
      return true;
    } catch (_) { return false; }
  }
  function stopVoices() {
    if (!ctx) return;
    const t=ctx.currentTime;
    for (const v of active) {
      try { v.env.gain.cancelScheduledValues(t); v.env.gain.setTargetAtTime(.00001,t,.004); v.src.stop(t+.022); } catch (_) {}
    }
  }
  function setMuted(value) {
    muted=Boolean(value);
    try { win.localStorage.setItem(key,muted?'1':'0'); } catch (_) {}
    if (out) {
      const t=ctx.currentTime;
      out.gain.cancelScheduledValues(t); out.gain.setTargetAtTime(muted?0:.72,t,.005);
      if (muted) stopVoices();
    }
    return muted;
  }
  function voice(src, filter, t, seconds, level, attack, offset) {
    if (active.size > 68) return;
    const env=ctx.createGain(), g=env.gain;
    g.setValueAtTime(.00001,t); g.exponentialRampToValueAtTime(level,t+attack);
    g.exponentialRampToValueAtTime(.00002,t+seconds);
    src.connect(filter||env); if (filter) filter.connect(env); env.connect(bus);
    const v={src,env}; active.add(v);
    src.onended=()=>{active.delete(v); try { src.disconnect(); if(filter)filter.disconnect(); env.disconnect(); }catch(_){} };
    if (offset!==undefined) src.start(t,offset); else src.start(t);
    src.stop(t+seconds+.01);
  }
  function tone(hz,t,seconds,level,type='sine',endHz=hz,attack=.006) {
    const osc=ctx.createOscillator(); osc.type=type;
    osc.frequency.setValueAtTime(hz,t);
    if (endHz!==hz) osc.frequency.exponentialRampToValueAtTime(endHz,t+seconds*.88);
    voice(osc,null,t,seconds,level,attack);
  }
  function steam(t,seconds,level,center,q=1.2) {
    const s=ctx.createBufferSource(), f=ctx.createBiquadFilter(); s.buffer=noise; s.loop=true;
    f.type='bandpass'; f.frequency.setValueAtTime(center,t); f.frequency.exponentialRampToValueAtTime(center*.58,t+seconds);
    f.Q.value=q;
    voice(s,f,t,seconds,level,.002,(sequence%11)*.011);
  }
  function bell(hz,t,decay,vol) {
    tone(hz,t,decay,vol); tone(hz*2.004,t,decay*.66,vol*.26);
    tone(hz*3.43,t,Math.max(.038,decay*.24),vol*.11);
  }
  function play(name) {
    if (!ready || muted || !ctx || !family.includes(name) || hidden()) return false;
    // AudioContext time does not advance while suspended: this leaves the user's first tap
    // queued at the beginning of the context instead of losing the initial interaction.
    if(ctx.state==='closed' || ctx.state==='interrupted') return false;
    const n=ctx.currentTime;
    if(last[name]!==undefined && n-last[name]<stagger[name]) return false;
    last[name]=n;sequence++;const t=n+.008;
    const varp=[1,.978,1.018,.991,1.009][sequence%5];
    try {
      if (name==='select') {
        steam(t,.025,.09,2250);
        bell(730*varp,t+.005,.105,.084);
      } else if (name==='commit') {
        tone(142,t,.115,.14,'sine',78); steam(t,.11,.16,1950);
        tone(481*varp,t+.047,.095,.065,'triangle');
        bell(659.25,t+.080,.31,.096);
      } else if (name==='tick') {
        tone((sequence%2?1290:1040)*varp,t,.036,.073,'sine',678);
        steam(t,.023,.11,2650,1.9);
      } else if (name==='reveal') {
        steam(t,.19,.21,2900,.8);
        [[392,0],[493.88,.068],[587.33,.142]].forEach(([f,d])=>bell(f,t+d,.24,.083));
        tone(132,t+.156,.18,.09,'sine',92);
      } else if (name==='win') {
        [[392,0],[493.88,.083],[587.33,.158],[783.99,.265],[987.77,.385]].forEach(([f,d],i)=>bell(f,t+d,i===4?.66:.31,.112));
        tone(196,t+.26,.56,.09,'triangle'); tone(293.66,t+.27,.48,.055);
        steam(t+.27,.095,.067,3700,.7);
      } else {
        // Informative not punitive: a warm latch, then a soft low note.
        steam(t,.056,.102,1550);
        tone(329.63,t,.18,.083,'triangle'); tone(261.63,t+.09,.29,.077);
      }
      return true;
    } catch (_) { return false; }
  }
  function refreshVisibility() {
    if (hidden()) { stopVoices(); stopMusicWhileAway(); return; }
    if (ctx && wantsMusic()) {
      try { resumeContext(); startMusic(); } catch (_) {}
    }
  }
  win.document?.addEventListener('visibilitychange',refreshVisibility);
  win.addEventListener?.('pagehide',()=>{pageAway=true;refreshVisibility();});
  win.addEventListener?.('pageshow',()=>{pageAway=false;refreshVisibility();});
  win.FruitSound=Object.freeze({
    unlock,setMuted,play,setPlayPaused(value){playPaused=Boolean(value);refreshVisibility();},get muted(){return muted;},
    setMusicMuted,setMusicPhase,get musicMuted(){return musicMuted;},
    get musicRequested(){return musicArmed;},
  });
})();
