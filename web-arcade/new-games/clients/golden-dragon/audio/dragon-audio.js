/**
 * Golden Dragon | original Web Audio score and seven effects. No fetches or asset licensing.
 * Call unlock() inside a real pointer/key event before doing anything asynchronous.
 * Independent stored Music / Effects preferences. A failed audio device never breaks game state.
 */
const NAME = 'golden-dragon.audio.v1';
const TAU = 2 * Math.PI, BEAT = 0.71;
const STOPGAP = { select:.052, commit:.23, tick:.08, fire:.64, thunder:.86, win:.70, miss:.47 };
const FREQ = n => 440 * 2 ** ((n - 69) / 12);
const PAD = [
  [38, [50, 57, 60, 65]],
  [34, [46, 53, 57, 60]],
  [31, [43, 50, 53, 62]],
  [33, [45, 52, 55, 60]],
];
const NOTES = {
  2:[74,.58], 4:[69,1.07], 7:[72,.69], 10:[77,1.36], 13:[72,.58], 
  16:[67,.94], 19:[74,.76], 22:[69,.69], 25:[76,.87], 27:[72,.78], 30:[67,.73],
};
export function createDragonAudio(host = globalThis) {
  let ac, fx, music, duck, limiter, bedNoise, hotUntil = 0;
  let started = false, away = false, disposed = false, timer, sleepTimer, scoreStep = 0, nextBeat = 0, playCount=0;
  let mut = { music:false, effects:false };
  const voices = new Set(), repeats = Object.create(null), doc = host.document;
  try {
    const v = JSON.parse(host.localStorage?.getItem(NAME) || '{}');
    for(const k of Object.keys(mut)) if(typeof v?.[k] === 'boolean') mut[k] = v[k];
  } catch (_) {}
  const later = (f, n) => host.setTimeout(f,n), clearLater = i => host.clearTimeout(i);
  const isAway = () => away || doc?.hidden === true;
  const validKind = k => k === 'music' || k === 'effects';
  const isMuted = k => validKind(k) && mut[k];
  function gain(n, value) {
    const o = ac.createGain(); o.gain.value = value; if(n) o.connect(n); return o;
  }
  function init() {
    const Audio = host.AudioContext || host.webkitAudioContext;
    if(!Audio) return false;
    try { ac = new Audio({latencyHint:'interactive'}); } catch (_) { ac = new Audio(); }
    const master = gain(ac.destination,.85);
    limiter = ac.createDynamicsCompressor();
    limiter.threshold.value = -13; limiter.ratio.value = 4;
    limiter.knee.value = 10; limiter.attack.value = .0035; limiter.release.value = .15;
    limiter.connect(master);
    fx = gain(limiter, mut.effects ? 0 : .84);
    music = gain(limiter, mut.music ? 0 : .23);
    duck = gain(music,1);
    const sr = ac.sampleRate;
    bedNoise = ac.createBuffer(1,Math.ceil(sr * 1.7),sr);
    let rnd = 0x6ba9d5e8, old = 0;
    const a = bedNoise.getChannelData(0);
    for (let i=0; i < a.length; i++) {
      rnd=(Math.imul(1664525,rnd)+1013904223)>>>0;
      const w=rnd/2147483648-1;
      old=Math.min(.97,Math.max(-.97,.83*old+.17*w));
      a[i]=w*.66+old*.31;
    }
    return true;
  }
  function volume(node,v) {
    if(!node || !ac) return;
    const t=ac.currentTime;
    node.gain.cancelScheduledValues(t);
    node.gain.setTargetAtTime(v,t,.012);
  }
  function end(layer) {
    if(!ac) return;
    const t=ac.currentTime;
    for(const v of voices) if(!layer || v.layer===layer) {
      try {
        const g=v.gain.gain;
        if(g.cancelAndHoldAtTime)g.cancelAndHoldAtTime(t);else g.cancelScheduledValues(t);
        g.setTargetAtTime(.00005,t,.007);
        v.source.stop(t+.038);
      } catch (_) {}
    }
  }
  function env(source, at, dur, loud, attack, layer, filter, pan=0, offset) {
    if(voices.size>92 || loud<=0) return;
    const nodes=[source];
    let node=source;
    if(filter){node.connect(filter); nodes.push(filter);node=filter;}
    const vGain=ac.createGain();node.connect(vGain);nodes.push(vGain);node=vGain;
    const g=vGain.gain;
    const held=Math.min(dur*.84,Math.max(.003,attack));
    g.setValueAtTime(.00005,at);
    g.exponentialRampToValueAtTime(loud,at+held);
    g.exponentialRampToValueAtTime(.00005,at+dur);
    if(pan && ac.createStereoPanner) {
      const p=ac.createStereoPanner(); p.pan.value=pan; node.connect(p);nodes.push(p);node=p;
    }
    node.connect(layer==='music'?duck:fx);
    const v={source,layer,gain:vGain}; voices.add(v);
    source.onended=()=>{voices.delete(v);for(const n of nodes)try{n.disconnect();}catch(_){}};
    if(offset===undefined)source.start(at);else source.start(at,offset);
    source.stop(at+dur+.012);
  }
  function tone(hz,at,dur,amp,opt={}) {
    const o=ac.createOscillator();o.type=opt.wave||'sine';
    o.frequency.setValueAtTime(hz,at);
    if(opt.to && opt.to!==hz) o.frequency.exponentialRampToValueAtTime(opt.to,at+dur*.89);
    env(o,at,dur,amp,opt.attack ?? .008,opt.layer||'effects',null,opt.pan||0);
  }
  function band(at,dur,amp,from,to,{mode='bandpass',q=.82,attack=.005,pan=0}={}) {
    const o=ac.createBufferSource();o.buffer=bedNoise;o.loop=true;
    const f=ac.createBiquadFilter();f.type=mode;f.Q.value=q;
    f.frequency.setValueAtTime(from,at);
    f.frequency.exponentialRampToValueAtTime(to,at+dur*.85);
    env(o,at,dur,amp,attack,'effects',f,pan,.032*((playCount*13 + Math.round(from))%38));
  }
  function metal(hz,at,dur,a,opt={}) {
    tone(hz,at,dur,a,opt);
    tone(hz*2.013,at+.003,dur*.57,a*.18,opt);
    tone(hz*2.713,at,Math.max(.029,dur*.28),a*.11,opt);
  }
  function swell(hz,at,dur,a,pan=0) {
    const o={attack:.42,layer:'music',pan};
    tone(hz,at,dur,a,o);
    tone(hz*2.002,at+.11,dur*.82,a*.095,{...o,pan:-pan*.54});
    tone(hz*.997,at+.037,dur*.92,a*.24,{...o,pan:pan*.65});
  }
  function musicBeat(step,t) {
    const index=step%32;
    if(index%8===0) {
      const [root, chord]=PAD[index>>3];
      swell(FREQ(root),t,6.23,.147,0);
      swell(FREQ(root+12),t+.11,4.72,.048,.10);
      for(let j=0;j<chord.length;j++)swell(FREQ(chord[j]),t+j*.108,5.19+(1-j)*.25,.033-j*.003,(j-1.5)*.28);
      tone(FREQ(root)*1.44,t+.03,.81,.068,{attack:.021,to:FREQ(root),layer:'music'});
    }
    if(index%8===4) {
      const r=FREQ(PAD[index>>3][0]+12);
      tone(r*1.38,t,.98,.057,{attack:.04,to:r,layer:'music'});
    }
    const m=NOTES[index];
    if(m) {
      const [n,d]=m,pan=index%4<2?-.39:.38;
      // Soft struck bronze with tempo-locked left/right delay taps.
      metal(FREQ(n),t,m[1]+.48,.064,{attack:.018,layer:'music',pan});
      metal(FREQ(n),t+BEAT*.45,d+.18,.018,{attack:.017,layer:'music',pan:-pan});
      tone(FREQ(n),t+BEAT*.86,d+.33,.009,{attack:.025,layer:'music',pan});
    }
  }
  function pulse() {
    if(!ac || isAway() || mut.music || !started) return;
    const now=ac.currentTime;
    if(nextBeat<now-.13)nextBeat=now+.058;
    // A modest horizon keeps each beat reliable on congested UI threads.
    for(let i=0;i<4 && nextBeat<now+.86;i++) {
      musicBeat(scoreStep++,nextBeat);nextBeat+=BEAT;
    }
  }
  function startScore() {
    if(timer !== undefined || !ac || mut.music || isAway())return;
    nextBeat=ac.currentTime+.074;
    pulse();
    timer=host.setInterval(pulse,250);
  }
  function stopScore() {
    if(timer!==undefined)host.clearInterval(timer);
    timer=undefined;end('music');scoreStep=0;
  }
  function safeResume() {
    if(ac?.state!=='running') {
      try { ac.resume()?.catch(()=>{}); } catch (_) {}
    }
  }
  function unlock() {
    if(disposed || isAway())return false;
    if(!started && host.navigator?.userActivation?.isActive===false)return false;
    try {
      if(!ac && !init()) return false;
      started=true;hotUntil=ac.currentTime+.36;
      if(sleepTimer!==undefined)clearLater(sleepTimer);
      sleepTimer=undefined;
      safeResume();startScore();return true;
    } catch (_) {return false;}
  }
  function refresh() {
    if(!started || !ac || disposed)return;
    if(sleepTimer!==undefined)clearLater(sleepTimer);
    sleepTimer=undefined;
    if(isAway()) {
      volume(fx,0);volume(music,0);stopScore();end('effects');
      sleepTimer=later(()=>{ if(isAway())try{ac.suspend()?.catch(()=>{});}catch(_){} },90);
    } else {
      safeResume();volume(fx,mut.effects?0:.84);volume(music,mut.music?0:.23);
      startScore();
    }
  }
  function setAway(value) { away=!!value;refresh();return away; }
  function setMuted(k,on) {
    if(!validKind(k) || disposed)return false;
    mut[k]=!!on;
    try { host.localStorage?.setItem(NAME,JSON.stringify(mut)); } catch (_) {}
    const a=isAway();
    if(k==='music') {
      volume(music,mut.music||a?0:.23);
      if(mut.music)stopScore();else if(started&&!a)startScore();
    } else {
      volume(fx,mut.effects||a?0:.84);
      if(mut.effects)end('effects');
    }
    return mut[k];
  }
  function lowerMusic(t,depth,hold) {
    if(!duck || mut.music)return;
    const d=duck.gain;
    d.cancelScheduledValues(t);
    d.setTargetAtTime(depth,t,.066);d.setTargetAtTime(1,t+hold,.29);
  }
  function play(name) {
    if(disposed || !started || !ac || isAway() || mut.effects || !Object.hasOwn(STOPGAP,name))return false;
    if(ac.state!=='running' && (ac.state!=='suspended' || ac.currentTime>hotUntil))return false;
    const now=ac.currentTime;
    if(repeats[name]!==undefined && now-repeats[name] < STOPGAP[name])return false;
    repeats[name]=now;
    const t=now+.012, variant=[1,.977,1.015,.994,1.026][++playCount%5];
    try {
      switch(name) {
        case 'select':
          band(t,.029,.087,2180,1480,{q:1.34});
          metal(524*variant,t+.005,.199,.153);
          break;
        case 'commit':
          tone(171,t,.32,.22,{to:69});
          band(t,.173,.245,1290,289,{attack:.007});
          metal(587*variant,t+.055,.402,.153);
          metal(740.0,t+.127,.50,.092,{pan:.12});
          break;
        case 'tick':
          tone(932*variant,t,.054,.117,{to:622});
          band(t,.028,.102,2730,1420,{q:1.59});
          break;
        case 'fire':
          lowerMusic(t,.40,.77);
          band(t,1.39,.466,1240,489,{attack:.12,q:.7,pan:-.13});
          band(t+.04,.99,.367,3870,815,{attack:.045,q:.78,pan:.15});
          band(t+.24,1.06,.148,275,176,{attack:.07,mode:'lowpass',q:.54});
          tone(111,t+.074,.76,.247,{attack:.11,to:67});
          for(let j=0;j<8;j++)band(t+.123+j*.07,.069+j*.011,.11/(1+j*.09),1850+j*259,941+j*81,{attack:.006,q:1.14,pan:j%2?.26:-.24});
          break;
        case 'thunder':
          lowerMusic(t,.36,.97);
          band(t,.247,.409,1120,585,{q:.72});
          band(t+.014,1.72,.438,412,125,{attack:.047,mode:'lowpass',q:.78});
          tone(89,t+.012,1.38,.295,{to:41});
          band(t+.18,1.35,.196,744,247,{attack:.16,pan:.31});
          band(t+.56,.78,.151,494,139,{attack:.12,pan:-.24});
          break;
        case 'win': {
          lowerMusic(t,.48,1.15);
          const melody=[[62,0],[69,.123],[74,.233],[76,.361],[81,.496],[86,.703]];
          tone(FREQ(38)*1.33,t,.94,.143,{to:FREQ(38),attack:.027});
          for(let j=0;j<melody.length;j++){
            const [n,off]=melody[j],fall=n>80?.81:.61,pan=(j%2?.22:-.18);
            metal(FREQ(n),t+off,fall,.161,{pan});
            tone(FREQ(n-12),t+off+.032,fall*.94,.045,{wave:'triangle',attack:.018,pan:-pan});
          }
          for (const n of [62,66,69])tone(FREQ(n),t+.49,1.37,.070,{attack:.098});
          band(t+.40,.7,.112,3820,2180,{attack:.18,pan:.2});
          break;
        }
        case 'miss':
          metal(FREQ(57),t,.39,.115);
          tone(FREQ(53),t+.13,.51,.111,{wave:'triangle',attack:.028});
          band(t+.09,.30,.084,740,332,{attack:.075});
          break;
      }
      return true;
    } catch (_) { return false; }
  }
  function destroy() {
    disposed=true;
    if(sleepTimer!==undefined)clearLater(sleepTimer);
    doc?.removeEventListener('visibilitychange',refresh);
    stopScore();
    if(ac) try { end();ac.close()?.catch(()=>{}); } catch(_) {}
  }
  doc?.addEventListener('visibilitychange',refresh);
  return Object.freeze({unlock, play, setMuted, isMuted, setAway, destroy});
}

