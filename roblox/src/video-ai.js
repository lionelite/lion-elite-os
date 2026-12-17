'use strict';

// Sends a gameplay video to an OpenAI model and returns its teardown reply.
//
// The OpenAI API takes images, not video files, so the video is sent as frames
// (each labelled with its mm:ss timestamp) plus the captions when there are any.
// That works with any vision model the owner picks, including one whose video
// support we cannot confirm from here. The reply is then checked by the same
// originality gate as a hand-pasted ChatGPT reply (video-teardown.js).

const fs = require('node:fs');
const path = require('node:path');

const PROMPT_FILE = path.join(__dirname, '..', 'video-teardown', 'PROMPT.md');
const MAX_FRAMES = 40;

/** The part of PROMPT.md meant for the model (between the copy markers). */
function extractPrompt(md = fs.readFileSync(PROMPT_FILE, 'utf8')) {
  const m = md.match(/copy from here\s*\n([\s\S]*?)\n-+ copy to here/);
  if (!m) throw new Error('PROMPT.md is missing its "copy from here" / "copy to here" markers.');
  return m[1].trim();
}

function mmss(seconds) {
  const s = Math.max(0, Math.round(seconds));
  return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
}

/** Evenly spaced frame times: at most MAX_FRAMES, never closer than 2 s apart. */
function frameTimes(durationSeconds, max = MAX_FRAMES) {
  if (!(durationSeconds > 0)) return [];
  const step = Math.max(2, durationSeconds / max);
  const times = [];
  for (let t = step / 2; t < durationSeconds && times.length < max; t += step) times.push(Math.round(t * 10) / 10);
  return times;
}

/** Body for POST /v1/responses. frames: [{ seconds, dataUrl }]. */
function buildRequest({ model, prompt, frames, transcript, videoUrl }) {
  if (!model) throw new Error('No model set. Set OPENAI_VIDEO_MODEL (the exact API name from platform.openai.com).');
  if (!frames || frames.length === 0) throw new Error('No frames were extracted from the video.');
  const content = [{
    type: 'input_text',
    text: [
      prompt,
      '',
      'The video is attached as still frames, in order. The text before each frame is its timestamp; use those timestamps.',
      videoUrl ? `Video link: ${videoUrl}` : null,
      transcript ? `Captions / speech from the video (timestamped):\n${transcript}` : 'No captions were available for this video.',
    ].filter((l) => l !== null).join('\n'),
  }];
  for (const f of frames) {
    content.push({ type: 'input_text', text: `Frame at ${mmss(f.seconds)}` });
    content.push({ type: 'input_image', image_url: f.dataUrl, detail: 'low' });
  }
  return { model, input: [{ role: 'user', content }] };
}

/** The model's text answer from a /v1/responses result. */
function extractText(res) {
  if (res && typeof res.output_text === 'string' && res.output_text.trim()) return res.output_text;
  const parts = [];
  for (const item of (res && res.output) || []) {
    for (const c of item.content || []) if (typeof c.text === 'string') parts.push(c.text);
  }
  if (!parts.length) throw new Error('The model returned no text.');
  return parts.join('\n');
}

async function askModel({ apiKey, body, fetchImpl = fetch, baseUrl = 'https://api.openai.com/v1' }) {
  if (!apiKey) throw new Error('OPENAI_API_KEY is not set.');
  const r = await fetchImpl(`${baseUrl}/responses`, {
    method: 'POST',
    headers: { authorization: `Bearer ${apiKey}`, 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
  const text = await r.text();
  if (!r.ok) {
    let msg = text.slice(0, 400);
    try { msg = JSON.parse(text).error.message || msg; } catch { /* keep raw */ }
    throw new Error(`OpenAI returned ${r.status}: ${msg}`);
  }
  return extractText(JSON.parse(text));
}

/** WebVTT captions to "mm:ss text" lines, de-duplicated (auto-captions repeat lines). */
function vttToTranscript(vtt, maxChars = 12000) {
  const lines = [];
  let at = null;
  let last = '';
  for (const raw of String(vtt).split(/\r?\n/)) {
    const time = raw.match(/^(\d{2}):(\d{2}):(\d{2})[.,]\d+\s+-->/) || raw.match(/^(\d{2}):(\d{2})[.,]\d+\s+-->/);
    if (time) {
      at = time.length === 4 ? (+time[1]) * 3600 + (+time[2]) * 60 + (+time[3]) : (+time[1]) * 60 + (+time[2]);
      continue;
    }
    const text = raw.replace(/<[^>]+>/g, '').trim();
    if (!text || at === null || /^(WEBVTT|Kind:|Language:|NOTE)/.test(text) || text === last) continue;
    lines.push(`${mmss(at)} ${text}`);
    last = text;
  }
  return lines.join('\n').slice(0, maxChars);
}

module.exports = { extractPrompt, frameTimes, buildRequest, extractText, askModel, vttToTranscript, mmss, MAX_FRAMES };
