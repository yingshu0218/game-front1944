// The single-threaded web build must not supply combat PCM on the render
// thread. Transfer each mono clip once, before the first firefight. Only
// the event, gain, position and timing cross the bridge during play.
(() => {
  const Audio = globalThis.AudioContext || globalThis.webkitAudioContext;
  if (!Audio) return false;
  let ctx;
  try {
    ctx = new Audio({latencyHint: 'interactive'});
    const clips = new Map(), layers = new Map();
    const input = ctx.createGain(), tone = ctx.createBiquadFilter();
    const compressor = ctx.createDynamicsCompressor(), safety = ctx.createWaveShaper();
    const master = ctx.createGain();
    tone.type = 'lowpass';
    tone.frequency.value = 18500;
    tone.Q.value = -3;
    compressor.threshold.value = -13;
    compressor.ratio.value = 3;
    compressor.knee.value = 6;
    compressor.attack.value = 0.003;
    compressor.release.value = 0.16;
    // Leave space for the independently playing weather and interface.
    // No waveshaping below the knee, including very quiet decays.
    safety.curve = Float32Array.from({length: 4097}, (_, i) => {
      const x = i / 2048 - 1, a = Math.abs(x);
      return a < 0.46 ? x : Math.sign(x) * (0.46 + 0.21 * Math.tanh((a - 0.46) / 0.21));
    });
    safety.oversample = '2x';
    input.connect(tone).connect(compressor).connect(safety).connect(master).connect(ctx.destination);
    const pans = Array.from({length: 17}, (_, i) => {
      const p = ctx.createStereoPanner();
      p.pan.value = (i - 8) * 0.105;
      p.connect(input);
      return p;
    });
    let held = false, muted = false, timer;
    function unlock() {
      if (ctx.state === 'suspended' || ctx.state === 'interrupted') ctx.resume().catch(() => {});
    }
    const gestures = ['pointerdown', 'keydown', 'touchend'];
    function interact() { if (!held || ctx.currentTime === 0) unlock(); }
    for (const type of gestures) globalThis.addEventListener(type, interact, true);
    function ramp(param, target, seconds = 0.008) {
      const t = ctx.currentTime;
      param.cancelScheduledValues(t);
      param.setValueAtTime(param.value, t);
      param.linearRampToValueAtTime(target, t + seconds);
    }
    function reset() {
      // Fade each current voice. A new round can start immediately on a
      // different node, without reviving any of these tails.
      for (const pool of layers.values()) {
        for (const voice of pool) {
          ramp(voice.gain.gain, 0);
          voice.src.stop(ctx.currentTime + 0.010);
        }
        pool.clear();
      }
    }
    globalThis.West1944Combat = {
      put(key, data, rate) {
        const bytes = atob(data);
        const buffer = ctx.createBuffer(1, bytes.length / 2, rate);
        const samples = buffer.getChannelData(0);
        for (let i = 0, j = 0; i < samples.length; i++, j += 2) {
          const bits = bytes.charCodeAt(j) | (bytes.charCodeAt(j + 1) << 8);
          samples[i] = (bits << 16 >> 16) / 32768;
        }
        clips.set(key, buffer);
      },
      play(layer, limit, key, amplitude, rate, pan, delay) {
        if (held || muted || ctx.state !== 'running' || !clips.has(key)) return false;
        if (!layers.has(layer)) layers.set(layer, new Set());
        const pool = layers.get(layer), now = ctx.currentTime;
        // A slow frame can defer onended callbacks even though the audio
        // thread has already finished. Retire such voices by audio time.
        for (const v of pool) if (v.end <= now) pool.delete(v);
        if (pool.size >= limit) return false;
        const src = ctx.createBufferSource(), gain = ctx.createGain();
        src.buffer = clips.get(key);
        src.playbackRate.value = rate;
        gain.gain.value = amplitude;
        src.connect(gain).connect(pans[Math.min(16, Math.max(0, Math.round(8 + 8 * pan)))]);
        const start = now + 0.009 + delay;
        const voice = {src, gain, end: start + src.buffer.duration / rate};
        pool.add(voice);
        src.onended = () => { pool.delete(voice); src.disconnect(); gain.disconnect(); };
        src.start(start);
        return true;
      },
      filter(amplitude, hz) {
        ramp(input.gain, amplitude, 0.018);
        ramp(tone.frequency, hz, 0.022);
      },
      pause(on) {
        held = on;
        clearTimeout(timer);
        ramp(master.gain, held || muted ? 0 : 1);
        if (on) {
          timer = setTimeout(() => { if (held && ctx.state === 'running') ctx.suspend().catch(() => {}); }, 20);
        } else unlock();
      },
      mute(on) {
        muted = on;
        if (on) reset();
        ramp(master.gain, held || muted ? 0 : 1);
      },
      reset,
      close() {
        clearTimeout(timer);
        for (const type of gestures) globalThis.removeEventListener(type, interact, true);
        ctx.close();
        delete globalThis.West1944Combat;
      }
    };
    return true;
  } catch (_) {
    if (ctx) ctx.close();
    return false;
  }
})()
