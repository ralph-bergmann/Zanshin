#!/usr/bin/env node
// Prints how loud an audio file is, beat by beat: the film's cut is laid on the music, and this shows where the
// music changes (the quiet opening, the hit, the lift, the last chord).
//
// One row per bar of four beats: the bar's start time, then per beat the level in dB (whole band) and, after
// the slash, the level below about 150 Hz (where a hit or a drum sits).
//
// Usage: node tools/audio-envelope.mjs <file> [bpm=100] [offset=0.015]
import { spawnSync } from "node:child_process";

const [file, bpmArg, offsetArg] = process.argv.slice(2);
if (!file) {
  console.error("usage: node tools/audio-envelope.mjs <file> [bpm] [offset]");
  process.exit(1);
}
const beat = 60 / Number(bpmArg || 100);
const offset = Number(offsetArg || 0.015);
const RATE = 11025;

const decoded = spawnSync(
  "ffmpeg",
  ["-v", "error", "-i", file, "-ac", "1", "-ar", String(RATE), "-f", "s16le", "-"],
  { maxBuffer: 1 << 28 },
);
if (decoded.status !== 0) {
  console.error(decoded.stderr.toString());
  process.exit(1);
}
const pcm = new Int16Array(decoded.stdout.buffer, decoded.stdout.byteOffset, decoded.stdout.length >> 1);

// A one-pole low-pass at about 150 Hz gives the low band.
const alpha = 1 - Math.exp((-2 * Math.PI * 150) / RATE);
const low = new Float32Array(pcm.length);
let state = 0;
for (let i = 0; i < pcm.length; i++) {
  state += alpha * (pcm[i] / 32768 - state);
  low[i] = state;
}

const db = (sum, count) => (count ? Math.round(10 * Math.log10(sum / count + 1e-10)) : -99);
const beats = Math.floor((pcm.length / RATE - offset) / beat);
let row = "";
for (let b = 0; b < beats; b++) {
  const from = Math.round((offset + b * beat) * RATE);
  const to = Math.min(pcm.length, Math.round((offset + (b + 1) * beat) * RATE));
  let all = 0;
  let bass = 0;
  for (let i = from; i < to; i++) {
    const sample = pcm[i] / 32768;
    all += sample * sample;
    bass += low[i] * low[i];
  }
  if (b % 4 === 0) row = `bar ${String(b / 4 + 1).padStart(2)}  ${(offset + b * beat).toFixed(2).padStart(6)}s `;
  row += `  ${String(db(all, to - from)).padStart(4)}/${String(db(bass, to - from)).padStart(4)}`;
  if (b % 4 === 3 || b === beats - 1) console.log(row);
}
console.log(`duration ${(pcm.length / RATE).toFixed(2)} s, beat ${beat.toFixed(3)} s, bar ${(4 * beat).toFixed(2)} s`);
