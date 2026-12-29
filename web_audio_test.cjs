// Optional standalone Web Audio regression. Requires node-web-audio-api.
// No browser APIs or network are needed outside the game.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const { AudioContext, OfflineAudioContext } = require('node-web-audio-api');
const code = fs.readFileSync('game/src/combat_audio.js', 'utf8');

function mixer(ctx) {
  const sandbox = { AudioContext: function () { return ctx; }, atob, Float32Array,
    setTimeout, clearTimeout, addEventListener() {}, removeEventListener() {} };
  assert.equal(vm.runInNewContext(code, sandbox), true);
  const mix = sandbox.West1944Combat;
  for (const file of fs.readdirSync('game/assets/foley').filter(n => n.endsWith('.wav'))) {
    const wav = fs.readFileSync('game/assets/foley/' + file);
    assert.equal(wav.readUInt16LE(22), 1);
    assert.equal(wav.readUInt16LE(34), 16);
    const pos = wav.indexOf('data') + 8;
    const data = wav.subarray(pos, pos + wav.readUInt32LE(pos - 4));
    mix.put(file, data.toString('base64'), wav.readUInt32LE(24));
  }
  mix.filter(.81, 18500);
  return mix;
}

async function output() {
  const ctx = new OfflineAudioContext(2, 96000, 48000);
  // Accept queued events before the offline render begins.
  Object.defineProperty(ctx, 'state', {value: 'running'});
  const mix = mixer(ctx);
  for (let i=0; i<32; i++) assert(mix.play(1,32,'report_1_0.wav',1,1,0,.01));
  assert.equal(mix.play(1,32,'report_0_2.wav',1,1,0,0),false);
  assert(mix.play(3,11,'wood.wav',.6,1,-1,.84));
  assert(mix.play(4,4,'pass1.wav',.6,1,1,1.39));
  const buffer = await ctx.startRendering();
  const left = buffer.getChannelData(0), right = buffer.getChannelData(1);
  let peak = 0;
  for (const channel of [left,right]) {
    for (const value of channel) peak = Math.max(peak,Math.abs(value));
  }
  const energy = (channel,t) => channel.subarray(t*48000,(t+.28)*48000).reduce((v,x) => v+x*x,0);
  assert(peak>.3 && peak<.93, peak);
  assert(energy(left,.84)>energy(right,.84)*4);
  assert(energy(right,1.39)>energy(left,1.39)*4);
  console.log('Overload and independent impact/passing positions PASS',peak.toFixed(3));
}

async function stall() {
  const ctx = new AudioContext({sinkId:{type:'none'},sampleRate:48000});
  try {
    const probe=ctx.createAnalyser();
    probe.fftSize=32768;
    probe.connect(ctx.destination);
    Object.defineProperty(ctx,'destination',{value:probe});
    const mix=mixer(ctx);
    await ctx.resume();
    // Include the 47 ms lead shared by the direct and reflected reports.
    const start=ctx.currentTime+.047;
    for (let i=0; i<8; i++) {
      assert(mix.play(0,12,'report_5_'+(i%7)+'.wav',.5,1,0,.05*i,2,.05,i+1));
    }
    // Hold the JavaScript event loop while the actual device thread runs.
    Atomics.wait(new Int32Array(new SharedArrayBuffer(4)),0,0,465);
    const samples = new Float32Array(probe.fftSize);
    probe.getFloatTimeDomainData(samples);
    const origin=samples.length-Math.round((ctx.currentTime-start)*ctx.sampleRate);
    const peaks=[];
    for (let i=0; i<8; i++) {
      const a=origin+Math.round((.05*i+.003)*ctx.sampleRate);
      peaks.push(samples.slice(a,a+.042*ctx.sampleRate).reduce((peak,x)=>Math.max(peak,Math.abs(x)),0));
    }
    assert(peaks.every(p=>p>.02),peaks);
    mix.mute(true);
    assert(!mix.play(1,32,'report_0_0.wav',1,1,0,0));
    mix.mute(false);
    mix.pause(true);
    assert(!mix.play(1,32,'report_0_0.wav',1,1,0,0));
    mix.pause(false);
    mix.reset();
    assert(mix.play(1,32,'report_0_0.wav',1,1,0,0));
    console.log('Eight scheduled attacks across 465ms JS stall, mute and restart PASS',peaks.map(p=>p.toFixed(2)).join(' '));
  } finally { await ctx.close(); }
}

// The driver can deliver only one of two MG rounds at the start of a
// burst, or a whole batch after a slow frame. Exercise actual source
// start times rather than checking only the durations of recorded clips.
function cadence() {
  const ctx = new OfflineAudioContext(2, 96000, 48000);
  let time = 0;
  Object.defineProperties(ctx, {
    state: {value:'running'},
    currentTime: {get:()=>time}
  });
  const starts = [];
  const source = ctx.createBufferSource.bind(ctx);
  ctx.createBufferSource = () => {
    const node = source();
    const schedule = node.start.bind(node);
    node.start = t => { starts.push(t); schedule(t); };
    return node;
  };
  const mix = mixer(ctx);
  const fire = (step, gun = 2, interval = .05, offset = 0) => {
    assert(mix.play(0,12,'report_5_1.wav',.28,1,0,offset,gun,interval,step));
    return starts.at(-1);
  };
  const near = (a,b) => assert(Math.abs(a-b)<1e-6, [a,b]);
  const first = fire(1,2,.05,.05);
  time = .123;
  near(fire(2), first+.05);
  near(fire(3,2,.05,.05), first+.10);
  const other = fire(1,4,.12);
  time = .199;
  near(fire(4),first+.15);
  near(fire(2,4,.12),other+.12);
  time = .36; // The next shot was held up past its deadline.
  const late = fire(5);
  assert(late>time);
  near(fire(6),late+.05);
  time = .37;
  const slow = fire(7,2,.2);
  near(fire(8,2,.2),slow+.2);
  mix.reset();
  time = .4;
  assert(fire(9,2,.2)<slow+.2);
  mix.mute(true);
  mix.mute(false);
  assert(fire(10,2,.2)<slow+.2);
  assert.equal(starts.length,12);
  console.log('Interleaved gunners, late frames, time scale, reset and mute PASS');
}

// A moving vehicle must modulate the same source through turns and
// acceleration. Its fade and pause must not steal an unrelated voice.
async function driveBy() {
  const ctx = new OfflineAudioContext(2, 48000, 48000);
  let clock = 0;
  Object.defineProperties(ctx, {
    state: {value:'running'},
    currentTime: {get:()=>clock}
  });
  const original = ctx.createBufferSource.bind(ctx);
  const voices = [];
  ctx.createBufferSource = () => {
    const v = original();
    voices.push(v);
    return v;
  };
  const bus = mixer(ctx);
  bus.engine('tread.wav', .5, .8, -1);
  clock = .22;
  bus.engine('tread.wav', .6, 1.08, 1);
  clock = .5;
  bus.engine('tread.wav', 0, 1, 1);
  assert.equal(voices.length, 1);
  assert(voices[0].loop);
  const rendered = await ctx.startRendering();
  const energy = (i, start, stop) => rendered.getChannelData(i)
    .subarray(start * 48000, stop * 48000).reduce((n,s) => n+s*s, 0);
  assert(energy(0,.06,.2) > 4*energy(1,.06,.2));
  assert(energy(1,.28,.46) > 4*energy(0,.28,.46));
  assert(energy(0,.65,.95)+energy(1,.65,.95) < 1e-6);
  console.log('Single moving engine, stereo crossing and clean stop PASS');
}

cadence();
output().then(driveBy).then(stall).catch(e=>{console.error(e);process.exitCode=1;});
