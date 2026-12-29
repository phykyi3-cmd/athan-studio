import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { AudioCache } from '../src/cache.js';
import { PriorityJobQueue } from '../src/queue.js';
import { createApp } from '../src/server.js';
import { Store } from '../src/store.js';

function startTestServer() {
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'athan-test-'));
  const store = new Store(path.join(tmpDir, 'db.json'), { enforceQuota: true });
  const cache = new AudioCache(path.join(tmpDir, 'cache'));
  const queue = new PriorityJobQueue({ maxConcurrent: 2, maxQueueLength: 20 });
  const app = createApp({
    store,
    cache,
    queue,
    outputsDir: path.join(tmpDir, 'outputs'),
    uploadsDir: path.join(tmpDir, 'uploads'),
  });

  return new Promise((resolve) => {
    const server = app.listen(0, '127.0.0.1', () => {
      const { port } = server.address();
      resolve({
        baseUrl: `http://127.0.0.1:${port}`,
        tmpDir,
        store,
        close: () =>
          new Promise((done) => {
            server.close(() => {
              fs.rmSync(tmpDir, { recursive: true, force: true });
              done();
            });
          }),
      });
    });
  });
}

async function pollJob(baseUrl, token, jobId, timeoutMs = 15000) {
  const start = Date.now();
  while (Date.now() - start < timeoutMs) {
    const res = await fetch(`${baseUrl}/api/v1/jobs/${jobId}`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    const body = await res.json();
    if (body.status === 'completed' || body.status === 'failed') {
      return body;
    }
    await new Promise((r) => setTimeout(r, 80));
  }
  throw new Error(`Timed out waiting for job ${jobId}`);
}

test('End-to-end commercial TTS flow: session, top-up redeem, queue, SHA-256 cache hit & voice clone', async () => {
  const srv = await startTestServer();
  try {
    // 1. Register device session
    const authRes = await fetch(`${srv.baseUrl}/api/v1/auth/session`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ deviceId: 'android-pixel-test-01', displayName: 'Mg Mg Studio' }),
    });
    assert.equal(authRes.status, 200);
    const { token, user } = await authRes.json();
    assert.ok(token.startsWith('ath_'));
    assert.equal(user.tier, 'free');

    // 2. Redeem Myanmar KBZPay demo top-up code -> upgrades to Pro tier with credits
    const redeemRes = await fetch(`${srv.baseUrl}/api/v1/account/redeem`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({ code: 'ATHAN-PRO-DEMO' }),
    });
    assert.equal(redeemRes.status, 200);
    const redeemed = await redeemRes.json();
    assert.equal(redeemed.user.tier, 'pro');
    assert.ok(redeemed.user.proCredits >= 20000);
    const creditsAfterRedeem = redeemed.user.proCredits;

    // 3. First TTS synthesis (Pro queued job -> demo synthesizer + auto SRT)
    const sampleText = 'မင်္ဂလာပါ ခင်ဗျာ။ ဒါက အသံ Studio ရဲ့ မြန်မာ AI အသံထုတ်စနစ် စမ်းသပ်မှု ဖြစ်ပါတယ်။';
    const synth1 = await fetch(`${srv.baseUrl}/api/v1/tts/synthesize`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        text: sampleText,
        provider: 'demo',
        voiceId: 'Puck',
        mood: 'STORY',
        mode: 'pro',
      }),
    });
    assert.equal(synth1.status, 202);
    const job1Snap = await synth1.json();
    assert.equal(job1Snap.priority, 'fast_track');

    const completed1 = await pollJob(srv.baseUrl, token, job1Snap.jobId);
    assert.equal(completed1.status, 'completed', `Job failed: ${completed1.error}`);
    assert.equal(completed1.result.cacheHit, false);
    assert.ok(completed1.result.audioUrl.endsWith('.wav'));
    assert.ok(completed1.result.srtUrl.endsWith('.srt'));
    const creditsAfterFirst = completed1.result.user.proCredits;
    assert.equal(creditsAfterFirst, creditsAfterRedeem - sampleText.length);

    // Verify SRT content is non-empty Burmese subtitles
    const srtRes = await fetch(completed1.result.srtUrl);
    assert.equal(srtRes.status, 200);
    const srtText = await srtRes.text();
    assert.ok(srtText.includes('-->'));
    assert.ok(srtText.includes('မင်္ဂလာပါ'));

    // 4. Second identical TTS synthesis -> instant SHA-256 Cache Hit (0 credits charged!)
    const synth2 = await fetch(`${srv.baseUrl}/api/v1/tts/synthesize`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        text: sampleText,
        provider: 'demo',
        voiceId: 'Puck',
        mood: 'STORY',
        mode: 'pro',
      }),
    });
    assert.equal(synth2.status, 200);
    const hit2 = await synth2.json();
    assert.equal(hit2.cacheHit, true);
    assert.equal(hit2.chargedCredits, 0);
    assert.equal(hit2.user.proCredits, creditsAfterFirst);

    // 5. Run Studio Noise-Reduction Filter on voice sample, then clone using cleaned sample
    const audioSampleRes = await fetch(completed1.result.audioUrl);
    const sampleBuf = Buffer.from(await audioSampleRes.arrayBuffer());

    const cleanForm = new FormData();
    cleanForm.append('strength', 'studio');
    cleanForm.append('sample', new Blob([sampleBuf], { type: 'audio/wav' }), 'sample.wav');
    const cleanRes = await fetch(`${srv.baseUrl}/api/v1/voices/clean-sample`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: cleanForm,
    });
    assert.equal(cleanRes.status, 200);
    const cleaned = await cleanRes.json();
    assert.ok(cleaned.cleanedSampleId.endsWith('_clean.wav'));
    assert.ok(cleaned.previewUrl.endsWith('.mp3'));

    const previewFetch = await fetch(cleaned.previewUrl);
    assert.equal(previewFetch.status, 200);
    assert.ok((await previewFetch.arrayBuffer()).byteLength > 1000);

    const cloneForm = new FormData();
    cloneForm.append('name', 'ကိုစည်သူ Voice Clone');
    cloneForm.append('provider', 'demo');
    cloneForm.append('cleanedSampleId', cleaned.cleanedSampleId);
    cloneForm.append('refText', 'မင်္ဂလာပါ ခင်ဗျာ။');

    const cloneRes = await fetch(`${srv.baseUrl}/api/v1/voices/clone`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: cloneForm,
    });
    assert.equal(cloneRes.status, 201);
    const clonedBody = await cloneRes.json();
    assert.equal(clonedBody.voice.name, 'ကိုစည်သူ Voice Clone');
    assert.equal(clonedBody.voice.refText, 'မင်္ဂလာပါ ခင်ဗျာ။');

    // 6. Fish Audio voice clone without API key must explicitly return HTTP 400 (never silently fake local-f5!)
    const missingKeyFishForm = new FormData();
    missingKeyFishForm.append('name', 'Fish No Key Test');
    missingKeyFishForm.append('provider', 'fish');
    missingKeyFishForm.append('cleanedSampleId', cleaned.cleanedSampleId);

    const fishNoKeyRes = await fetch(`${srv.baseUrl}/api/v1/voices/clone`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: missingKeyFishForm,
    });
    assert.equal(fishNoKeyRes.status, 400);
    const fishNoKeyBody = await fishNoKeyRes.json();
    assert.ok(String(fishNoKeyBody.error || '').includes('Fish Audio API Key'));

    // 7. Verify Fish Audio MessagePack inline zero-shot payload encoding
    const { encode, decode } = await import('@msgpack/msgpack');
    const packed = encode({
      text: 'မင်္ဂလာပါ',
      format: 'mp3',
      references: [{ audio: new Uint8Array([1, 2, 3, 4]), text: 'နမူနာ' }],
    });
    const unpacked = decode(packed);
    assert.equal(unpacked.text, 'မင်္ဂလာပါ');
    assert.equal(unpacked.references.length, 1);
    assert.equal(unpacked.references[0].audio.length, 4);

    // 8. OpenRouter voice clone: succeeds (201) if server OPENROUTER_API_KEY is configured, else 400
    const missingOrForm = new FormData();
    missingOrForm.append('name', 'OpenRouter Key Check Test');
    missingOrForm.append('provider', 'openrouter');
    missingOrForm.append('cleanedSampleId', cleaned.cleanedSampleId);

    const orRes = await fetch(`${srv.baseUrl}/api/v1/voices/clone`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: missingOrForm,
    });
    if (process.env.OPENROUTER_API_KEY) {
      assert.equal(orRes.status, 201);
      const orBody = await orRes.json();
      assert.equal(orBody.voice.provider, 'openrouter');
    } else {
      assert.equal(orRes.status, 400);
      const orBody = await orRes.json();
      assert.ok(String(orBody.error || '').includes('OpenRouter API Key'));
    }

    // 9. Gemini 3.8 native Burmese voice clone without key/consent must return HTTP 400 clearly
    const missingGeminiForm = new FormData();
    missingGeminiForm.append('name', 'Gemini Check Test');
    missingGeminiForm.append('provider', 'gemini');
    missingGeminiForm.append('cleanedSampleId', cleaned.cleanedSampleId);

    const gemNoKeyRes = await fetch(`${srv.baseUrl}/api/v1/voices/clone`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${token}` },
      body: missingGeminiForm,
    });
    assert.equal(gemNoKeyRes.status, 400);
    const gemNoKeyBody = await gemNoKeyRes.json();
    assert.ok(
      String(gemNoKeyBody.error || '').includes('Gemini API Key') ||
        String(gemNoKeyBody.error || '').includes('Consent Audio'),
    );
  } finally {
    await srv.close();
  }
});
