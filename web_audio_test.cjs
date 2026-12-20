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
    const start=ctx.currentTime;
    for (let i=0; i<8; i++) {
      assert(mix.play(0,12,'report_5_'+(i%7)+'.wav',.5,1,0,.05*i));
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

output().then(stall).catch(e=>{console.error(e);process.exitCode=1;});
