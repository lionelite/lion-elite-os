#!/usr/bin/env node
'use strict';

// npm run roblox:video:ai -- <video link or file> [--model <name>]
//
// One step from a gameplay video to a checked concept: downloads the video
// (yt-dlp, links only), takes timestamped frames (ffmpeg), sends them with the
// teardown prompt to the OpenAI model in OPENAI_VIDEO_MODEL, saves the reply and
// runs the same originality check as `npm run roblox:video`.
//
// Needs OPENAI_API_KEY. Read-only toward Roblox; the only paid call is OpenAI.

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const ai = require('../roblox/src/video-ai');
const checker = require('./roblox-video');

const OUT = path.join(__dirname, '..', 'roblox', 'output', 'video-replies');

function sh(cmd, args) {
  return execFileSync(cmd, args, { encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 64 * 1024 * 1024 });
}

/** Download a link into dir; returns { file, transcript }. */
function download(url, dir) {
  sh('yt-dlp', ['-q', '--no-playlist', '-f', 'mp4/bestvideo[height<=720]+bestaudio/best', '--merge-output-format', 'mp4',
    '--write-subs', '--write-auto-subs', '--sub-langs', 'en.*,en', '--sub-format', 'vtt',
    '-o', path.join(dir, 'video.%(ext)s'), url]);
  const files = fs.readdirSync(dir);
  const video = files.find((f) => /^video\.(mp4|mkv|webm|mov)$/.test(f));
  if (!video) throw new Error('yt-dlp did not produce a video file.');
  const vtt = files.find((f) => f.endsWith('.vtt'));
  return { file: path.join(dir, video), transcript: vtt ? ai.vttToTranscript(fs.readFileSync(path.join(dir, vtt), 'utf8')) : '' };
}

function frames(file, dir) {
  const duration = Number(sh('ffprobe', ['-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', file]).trim());
  return ai.frameTimes(duration).map((seconds, i) => {
    const out = path.join(dir, `f${String(i).padStart(3, '0')}.jpg`);
    sh('ffmpeg', ['-v', 'error', '-y', '-ss', String(seconds), '-i', file, '-frames:v', '1', '-vf', 'scale=768:-2', '-q:v', '5', out]);
    return { seconds, dataUrl: `data:image/jpeg;base64,${fs.readFileSync(out).toString('base64')}` };
  });
}

async function run(argv = process.argv.slice(2), deps = {}) {
  const log = deps.log || console.log;
  const source = argv.find((a) => !a.startsWith('--'));
  const mi = argv.indexOf('--model');
  const model = (mi >= 0 && argv[mi + 1]) || process.env.OPENAI_VIDEO_MODEL;
  if (!source) {
    log('Usage: npm run roblox:video:ai -- <video link or file> [--model <name>]');
    return 2;
  }
  const isUrl = /^https?:\/\//i.test(source);
  const work = fs.mkdtempSync(path.join(os.tmpdir(), 'rbx-video-'));
  try {
    const got = deps.download ? deps.download(source, work) : isUrl ? download(source, work) : { file: path.resolve(source), transcript: '' };
    const shots = deps.frames ? deps.frames(got.file, work) : frames(got.file, work);
    log(`Video: ${source}  frames: ${shots.length}  captions: ${got.transcript ? 'yes' : 'none'}  model: ${model || '(not set)'}`);

    const body = ai.buildRequest({ model, prompt: ai.extractPrompt(), frames: shots, transcript: got.transcript, videoUrl: isUrl ? source : null });
    const reply = await ai.askModel({ apiKey: process.env.OPENAI_API_KEY, body, fetchImpl: deps.fetch || fetch });

    const outDir = deps.outDir || OUT;
    fs.mkdirSync(outDir, { recursive: true });
    const replyFile = path.join(outDir, `${new Date().toISOString().replace(/[:.]/g, '-')}.json`);
    fs.writeFileSync(replyFile, reply);
    log(`Saved the model's reply to ${path.relative(process.cwd(), replyFile)}`);
    return (deps.check || checker.run)([replyFile], log);
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
}

if (require.main === module) {
  run().then((code) => { process.exitCode = code; }).catch((e) => {
    console.error(`[roblox:video:ai] ${e.message}`);
    process.exitCode = 1;
  });
}

module.exports = { run };
