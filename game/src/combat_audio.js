// The single-threaded web build must not supply combat PCM on the render
// thread. Transfer each mono clip once, before the first firefight. Only
// the event, gain, position and timing cross the bridge during play.
(() => {
  const Audio = globalThis.AudioContext || globalThis.webkitAudioContext;
  if (!Audio) return false;
  let ctx;
  try {
    // The interactive preset requests tiny device buffers. Budget several
    // render quanta for a busy single-threaded WebAssembly frame.
    ctx = new Audio({latencyHint: 0.064});
    const clips = new Map(), layers = new Map();
    const input = ctx.createGain(), tone = ctx.createBiquadFilter();
    const compressor = ctx.createDynamicsCompressor(), safety = ctx.createWaveShaper();
    const master = ctx.createGain();
    tone.type = 'lowpass';
    tone.frequency.value = 18500;
    tone.Q.value = -3;
    compressor.threshold.value = -11.5;
    compressor.ratio.value = 3;
    compressor.knee.value = 6;
    compressor.attack.value = 0.003;
    compressor.release.value = 0.13;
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
    // Two diffuse early returns of the actual nearby reports. Darken
    // the reflected sound and send it across the field, leaving the
    // direct sound and positional cues intact. No delayed feedback.
    const room = ctx.createBiquadFilter(), walls = ctx.createBiquadFilter();
    room.type = 'highpass';
    room.frequency.value = 165;
    walls.type = 'lowpass';
    walls.frequency.value = 3100;
    room.connect(walls);
    for (const [seconds, level, side] of [[.027, .102, 2], [.067, .078, 15]]) {
      const bounce = ctx.createDelay(.1), send = ctx.createGain();
      bounce.delayTime.value = seconds;
      send.gain.value = level;
      walls.connect(bounce).connect(send).connect(pans[side]);
    }
    const bursts = new Map();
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
    // Unlike a burst of short events, a moving tank needs a single
    // continuous source whose phase survives speed and camera changes.
    let drive = null;
    function stopEngine() {
      if (!drive) return;
      ramp(drive.gain.gain, 0, .028);
      drive.src.stop(ctx.currentTime + .035);
      drive = null;
    }
    function engine(key, volume, rate, side) {
      if (held || muted || ctx.state !== 'running' || !clips.has(key)) return;
      if (!(volume > 0)) { stopEngine(); return; }
      if (!drive) {
        const src = ctx.createBufferSource(), gain = ctx.createGain();
        const pan = ctx.createStereoPanner();
        src.buffer = clips.get(key);
        src.loop = true;
        src.playbackRate.value = rate;
        gain.gain.value = 0;
        pan.pan.value = side * .82;
        src.connect(gain).connect(pan).connect(input);
        src.onended = () => { src.disconnect(); gain.disconnect(); pan.disconnect(); };
        src.start();
        drive = {src, gain, pan};
      }
      ramp(drive.gain.gain, volume, .035);
      ramp(drive.src.playbackRate, rate, .05);
      ramp(drive.pan.pan, side * .82, .035);
    }
    function reset() {
      stopEngine();
      bursts.clear();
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
      engine,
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
      play(layer, limit, key, amplitude, rate, pan, delay, gun = -1, period = 0, step = 0) {
        if (held || muted || ctx.state !== 'running' || !clips.has(key)) return false;
        if (!layers.has(layer)) layers.set(layer, new Set());
        const pool = layers.get(layer), now = ctx.currentTime;
        // A slow frame can defer onended callbacks even though the audio
        // thread has already finished. Retire such voices by audio time.
        for (const v of pool) if (v.end <= now) pool.delete(v);
        // Only schedule rounds that actually left the weapon. On a slow
        // frame the second half of one burst can arrive before the first
        // half has sounded. Keep its cadence on the audio clock, never
        // compress overdue shots into a single loud transient.
        const burst = gun >= 0 && period > 0 && step > 0;
        const last = burst && bursts.get(gun);
        // Keep pressure, reflections and direct fire on the same lead.
        // A near miss or a surface strike already has its own flight time.
        const muzzle = layer <= 2 || (layer === 5 && !key.includes('dive'));
        let start = now + (muzzle ? 0.047 : 0.012) + delay;
        if (last && last.step + 1 === step && last.period === period &&
            start - last.start - period < 0.45) {
          start = Math.max(now + 0.007, last.start + period);
        }
        const buffer = clips.get(key);
        const end = start + buffer.duration / rate;
        // Count overlaps at the scheduled time. Pending rounds for a
        // later frame should not displace a currently audible round.
        if (pool.size >= limit) {
          if (pool.size >= 2 * limit) return false;
          let busy = 0;
          for (const v of pool) if (v.end > start && v.start < end) busy++;
          if (busy >= limit) return false;
        }
        const src = ctx.createBufferSource(), gain = ctx.createGain();
        src.buffer = buffer;
        src.playbackRate.value = rate;
        gain.gain.value = amplitude;
        src.connect(gain).connect(pans[Math.min(16, Math.max(0, Math.round(8 + 8 * pan)))]);
        if (key.includes('report_')) gain.connect(room);
        if (burst) bursts.set(gun, {start, step, period});
        const voice = {src, gain, start, end};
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
        if (held) bursts.clear();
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
        reset();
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
