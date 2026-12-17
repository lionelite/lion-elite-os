'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const ai = require('../src/video-ai');
const { run } = require('../../scripts/roblox-video-ai');

const EXAMPLE = fs.readFileSync(path.join(__dirname, '..', 'video-teardown', 'example-reply.json'), 'utf8');

test('the prompt sent to the model is the PROMPT.md block, schema included', () => {
  const p = ai.extractPrompt();
  assert.match(p, /^You are a senior Roblox game designer/);
  assert.match(p, /"schemaVersion": 1/);
  assert.doesNotMatch(p, /copy from here|copy to here/);
});

test('frames are evenly spaced, capped, and never under 2 s apart', () => {
  assert.equal(ai.frameTimes(600).length, ai.MAX_FRAMES);
  const short = ai.frameTimes(10);
  assert.equal(short.length, 5);
  for (let i = 1; i < short.length; i++) assert.ok(short[i] - short[i - 1] >= 2);
  assert.deepEqual(ai.frameTimes(0), []);
});

test('each frame is labelled with its timestamp and the model is required', () => {
  const frames = [{ seconds: 5, dataUrl: 'data:image/jpeg;base64,AA' }, { seconds: 75, dataUrl: 'data:image/jpeg;base64,BB' }];
  const body = ai.buildRequest({ model: 'm', prompt: 'P', frames, transcript: '' });
  const texts = body.input[0].content.filter((c) => c.type === 'input_text').map((c) => c.text);
  assert.ok(texts.includes('Frame at 00:05') && texts.includes('Frame at 01:15'));
  assert.equal(body.input[0].content.filter((c) => c.type === 'input_image').length, 2);
  assert.throws(() => ai.buildRequest({ model: '', prompt: 'P', frames }), /OPENAI_VIDEO_MODEL/);
  assert.throws(() => ai.buildRequest({ model: 'm', prompt: 'P', frames: [] }), /No frames/);
});

test('captions become de-duplicated timestamped lines', () => {
  const vtt = 'WEBVTT\nKind: captions\n\n00:00:01.000 --> 00:00:03.000\nhatch the <c>egg</c>\n\n00:00:02.000 --> 00:00:04.000\nhatch the egg\n\n00:01:05.000 --> 00:01:07.000\nrebirth now\n';
  assert.equal(ai.vttToTranscript(vtt), '00:01 hatch the egg\n01:05 rebirth now');
});

test('reads text from either output_text or the output array', () => {
  assert.equal(ai.extractText({ output_text: 'x' }), 'x');
  assert.equal(ai.extractText({ output: [{ content: [{ type: 'output_text', text: 'y' }] }] }), 'y');
  assert.throws(() => ai.extractText({ output: [] }), /no text/);
});

test('end to end: frames go to OpenAI, the reply is saved and checked', async () => {
  const out = fs.mkdtempSync(path.join(os.tmpdir(), 'vai-'));
  const calls = [];
  const fakeFetch = async (url, init) => {
    calls.push({ url, init });
    return { ok: true, status: 200, text: async () => JSON.stringify({ output_text: EXAMPLE }) };
  };
  process.env.OPENAI_API_KEY = 'test-key';
  const logs = [];
  let checked = null;
  const code = await run(['clip.mp4', '--model', 'gpt-test'], {
    log: (l) => logs.push(l),
    download: null,
    frames: () => [{ seconds: 3, dataUrl: 'data:image/jpeg;base64,AA' }],
    fetch: fakeFetch,
    outDir: out,
    check: (args) => { checked = fs.readFileSync(args[0], 'utf8'); return 0; },
  });
  delete process.env.OPENAI_API_KEY;
  assert.equal(code, 0);
  assert.equal(calls[0].url, 'https://api.openai.com/v1/responses');
  assert.equal(calls[0].init.headers.authorization, 'Bearer test-key');
  assert.equal(JSON.parse(calls[0].init.body).model, 'gpt-test');
  assert.equal(checked, EXAMPLE);
  assert.ok(!logs.join('\n').includes('test-key'), 'the API key is never logged');
});

test('an OpenAI error is reported with its message', async () => {
  const fetchImpl = async () => ({ ok: false, status: 404, text: async () => JSON.stringify({ error: { message: 'model not found' } }) });
  await assert.rejects(ai.askModel({ apiKey: 'k', body: {}, fetchImpl }), /404: model not found/);
});
