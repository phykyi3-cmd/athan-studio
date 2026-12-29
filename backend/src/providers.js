import { execFile, spawn } from 'node:child_process';
import crypto from 'node:crypto';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import readline from 'node:readline';
import { promisify } from 'node:util';
import { encode as msgpackEncode } from '@msgpack/msgpack';
import { config } from './config.js';

const execFileAsync = promisify(execFile);

export const MOOD_STYLES = {
  STORY: {
    labelMm: 'ပုံပြော / YouTube',
    labelEn: 'Storyteller',
    promptStyle: 'Warm, charismatic young Burmese storyteller with natural conversational Yangon rhythm and smooth intonation',
    speedHint: 1.0,
    rateDelta: 4,
    pitchDelta: 1,
  },
  NEWS: {
    labelMm: 'သတင်း / တရားဝင်',
    labelEn: 'News Anchor',
    promptStyle: 'Clear, authoritative, crisp Burmese broadcast news presenter with steady pacing',
    speedHint: 0.98,
    rateDelta: 0,
    pitchDelta: 0,
  },
  COMEDY: {
    labelMm: 'ဟာသ / သွက်လက်',
    labelEn: 'Funny & Lively',
    promptStyle: 'Playful, energetic, witty Burmese comedian with punchy comedic timing and lively pitch contrast',
    speedHint: 1.08,
    rateDelta: 10,
    pitchDelta: 4,
  },
  EMOTIONAL: {
    labelMm: 'ခံစားချက် / နူးညံ့',
    labelEn: 'Emotional & Soft',
    promptStyle: 'Gentle, heartfelt, expressive Burmese narrator speaking warmly with emotional depth',
    speedHint: 0.93,
    rateDelta: -7,
    pitchDelta: -3,
  },
  HYPE: {
    labelMm: 'စိတ်လှုပ်ရှား / ကြော်ငြာ',
    labelEn: 'Promo & Hype',
    promptStyle: 'Excited, high-energy Burmese TikTok and commercial host with bold upbeat emphasis',
    speedHint: 1.12,
    rateDelta: 13,
    pitchDelta: 6,
  },
  SUSPENSE: {
    labelMm: 'လျှို့ဝှက် / သည်းထိတ်ရင်ဖို',
    labelEn: 'Suspense',
    promptStyle: 'Deep, mysterious, slow-paced Burmese documentary narrator building dramatic tension',
    speedHint: 0.91,
    rateDelta: -8,
    pitchDelta: -7,
  },
};

export const PRESET_VOICES = [
  { id: 'Puck', name: 'ကိုပက် (Puck)', gender: 'male', provider: 'gemini', tag: 'ပုံပြော / ဟာသ', proOnly: false },
  { id: 'Aoede', name: 'မအေအိုဒီ (Aoede)', gender: 'female', provider: 'gemini', tag: 'သွက်လက် / Reels', proOnly: false },
  { id: 'Charon', name: 'ဦးခရွန် (Charon)', gender: 'male', provider: 'gemini', tag: 'အသံဩဇာ / မှတ်တမ်း', proOnly: false },
  { id: 'Kore', name: 'မကိုရီ (Kore)', gender: 'female', provider: 'gemini', tag: 'နူးညံ့ / Audiobook', proOnly: false },
  { id: 'Fenrir', name: 'ကိုဖန်ရီ (Fenrir)', gender: 'male', provider: 'gemini', tag: 'စိတ်လှုပ်ရှား / ကြော်ငြာ', proOnly: true },
  { id: 'fish-default', name: 'Fish Burmese Studio', gender: 'neutral', provider: 'fish', tag: 'Voice Clone Ready', proOnly: true },
  { id: '21m00Tcm4TlvDq8ikWAM', name: 'ElevenLabs Multilingual v3', gender: 'female', provider: 'elevenlabs', tag: 'Ultra-HD Pro', proOnly: true },
];

/**
 * Distinct per-voice Burmese acoustic profiles so every voice card in the horizontal
 * scroll has a clearly distinct character, pitch, speed, and studio EQ timbre!
 */
const VOICE_CHARACTERS = {
  Puck: {
    edgeVoice: 'my-MM-ThihaNeural',
    baseRate: 8,
    basePitch: 6,
    eqFilter: 'highpass=f=85,equalizer=f=2800:width_type=o:width=1.2:g=3.0,acompressor=threshold=-17dB:ratio=2.5',
  },
  Aoede: {
    edgeVoice: 'my-MM-NilarNeural',
    baseRate: 10,
    basePitch: 7,
    eqFilter: 'highpass=f=110,equalizer=f=3600:width_type=o:width=1.2:g=3.2,treble=g=2.0:f=8000',
  },
  Charon: {
    edgeVoice: 'my-MM-ThihaNeural',
    baseRate: -6,
    basePitch: -15,
    eqFilter: 'highpass=f=65,equalizer=f=125:width_type=o:width=1.0:g=5.0,equalizer=f=2600:width_type=o:width=1.2:g=1.5,acompressor=threshold=-16dB:ratio=3.0',
  },
  Kore: {
    edgeVoice: 'my-MM-NilarNeural',
    baseRate: -7,
    basePitch: -7,
    eqFilter: 'highpass=f=90,equalizer=f=220:width_type=o:width=1.0:g=3.0,lowpass=f=8500,acompressor=threshold=-19dB:ratio=2.2',
  },
  Fenrir: {
    edgeVoice: 'my-MM-ThihaNeural',
    baseRate: 14,
    basePitch: -4,
    eqFilter: 'highpass=f=80,equalizer=f=180:width_type=o:width=1.0:g=3.5,equalizer=f=3400:width_type=o:width=1.1:g=4.0,acompressor=threshold=-15dB:ratio=3.6',
  },
  'fish-default': {
    edgeVoice: 'my-MM-ThihaNeural',
    baseRate: 1,
    basePitch: -2,
    eqFilter: 'highpass=f=80,equalizer=f=160:width_type=o:width=1.0:g=2.5,equalizer=f=3000:width_type=o:width=1.2:g=2.2,acompressor=threshold=-17dB:ratio=2.6',
  },
  '21m00Tcm4TlvDq8ikWAM': {
    edgeVoice: 'my-MM-NilarNeural',
    baseRate: 0,
    basePitch: 0,
    eqFilter: 'highpass=f=95,equalizer=f=250:width_type=o:width=1.0:g=2.0,equalizer=f=3400:width_type=o:width=1.2:g=2.4,acompressor=threshold=-18dB:ratio=2.4',
  },
};

function formatSigned(value, unit) {
  const rounded = Math.round(value);
  return `${rounded >= 0 ? '+' : ''}${rounded}${unit}`;
}

function extractGeminiAudioBase64(body) {
  if (Array.isArray(body?.steps)) {
    for (const step of body.steps) {
      if (Array.isArray(step?.content)) {
        for (const part of step.content) {
          if (part?.type === 'audio' && part?.data) return part.data;
        }
      }
    }
  }
  if (Array.isArray(body?.outputs)) {
    for (const out of body.outputs) {
      if (out?.type === 'audio' && out?.data) return out.data;
    }
  }
  if (body?.output_audio?.data) return body.output_audio.data;
  return null;
}

export async function synthesizeWithGemini({ apiKey, text, voiceId = 'Puck', mood = 'STORY' }) {
  if (!apiKey) throw new Error('Server GEMINI_API_KEY မထည့်ရသေးပါ။');
  const styleInfo = MOOD_STYLES[mood] || MOOD_STYLES.STORY;
  const models = ['gemini-3.8-flash-tts', 'gemini-3.8-flash-lite-tts'];
  let lastError = null;

  for (const model of models) {
    const payload = {
      model,
      input: [
        {
          type: 'user_input',
          content: [
            {
              type: 'text',
              text: String(text).replace(/\[pause\]/gi, '...'),
              annotations: [
                {
                  type: 'speech_metadata',
                  style: styleInfo.promptStyle,
                },
              ],
            },
          ],
        },
      ],
      response_format: { type: 'audio' },
      generation_config: {
        speech_config: [{ voice: voiceId || 'Puck' }],
      },
    };

    const res = await fetch('https://generativelanguage.googleapis.com/v1beta/interactions', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': apiKey,
      },
      body: JSON.stringify(payload),
    });

    if (res.ok) {
      const json = await res.json();
      const b64 = extractGeminiAudioBase64(json);
      if (!b64) {
        throw new Error(`Gemini TTS response တွင် audio data မပါဝင်ပါ (model: ${model})`);
      }
      return {
        audioBuffer: Buffer.from(b64, 'base64'),
        ext: 'wav',
        mimeType: 'audio/wav',
        provider: 'gemini',
        modelUsed: model,
      };
    }

    const errText = await res.text().catch(() => '');
    lastError = new Error(`Gemini TTS (${model}) HTTP ${res.status}: ${errText.slice(0, 220)}`);
    if (![429, 500, 503, 504].includes(res.status)) {
      break;
    }
  }

  throw lastError || new Error('Gemini TTS synthesis failed');
}

export async function synthesizeWithFishAudio({ apiKey, text, voiceId, clonedVoiceMeta = null }) {
  if (!apiKey) throw new Error('Fish Audio API Key မထည့်ရသေးပါ။');

  const useInlineRef =
    voiceId === 'inline_ref' &&
    clonedVoiceMeta?.samplePath &&
    fs.existsSync(clonedVoiceMeta.samplePath);

  let requestBody;
  let contentType;

  if (useInlineRef) {
    // Fish Audio Zero-Shot Inline Reference Cloning via MessagePack (works on Free $0 s3-pro-free!)
    const refAudioBytes = new Uint8Array(fs.readFileSync(clonedVoiceMeta.samplePath));
    const msgpackPayload = {
      text,
      format: 'mp3',
      mp3_bitrate: 128,
      latency: 'balanced',
      references: [
        {
          audio: refAudioBytes,
          text: String(clonedVoiceMeta.refText || '').trim(),
        },
      ],
    };
    requestBody = Buffer.from(msgpackEncode(msgpackPayload));
    contentType = 'application/msgpack';
  } else {
    const body = {
      text,
      format: 'mp3',
      mp3_bitrate: 128,
      latency: 'balanced',
    };
    if (voiceId && voiceId !== 'fish-default' && voiceId !== 'inline_ref') {
      body.reference_id = voiceId;
    }
    requestBody = JSON.stringify(body);
    contentType = 'application/json';
  }

  // Try paid s3-pro first; automatically fall back to $0 free tier models when balance is 0!
  const models = ['s3-pro', 's3-pro-free', 's2.1-pro-free'];
  let lastError = null;

  for (const model of models) {
    const res = await fetch('https://api.fish.audio/v1/tts', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': contentType,
        model,
      },
      body: requestBody,
    });

    if (res.ok) {
      const arr = await res.arrayBuffer();
      return {
        audioBuffer: Buffer.from(arr),
        ext: 'mp3',
        mimeType: 'audio/mpeg',
        provider: 'fish',
        modelUsed: useInlineRef ? `${model} (inline-clone)` : model,
      };
    }

    const errText = await res.text().catch(() => '');
    console.error('[Fish Audio TTS]', { model, inline: useInlineRef, status: res.status, detail: errText.slice(0, 180) });
    if (res.status === 401) {
      throw Object.assign(
        new Error('Fish Audio API Key မမှန်ကန်ပါ (HTTP 401) — Key အသစ် ပြန်စစ်ပေးပါ။'),
        { statusCode: 401 },
      );
    }
    lastError = new Error(`Fish Audio (${model}) HTTP ${res.status}: ${errText.slice(0, 220)}`);
    if (![400, 402, 403, 429].includes(res.status)) {
      break;
    }
  }

  throw lastError || new Error('Fish Audio synthesis failed');
}

export async function synthesizeWithElevenLabs({ apiKey, text, voiceId = '21m00Tcm4TlvDq8ikWAM' }) {
  if (!apiKey) throw new Error('Server ELEVENLABS_API_KEY မထည့်ရသေးပါ။');
  const targetVoice = voiceId || '21m00Tcm4TlvDq8ikWAM';
  const res = await fetch(`https://api.elevenlabs.io/v1/text-to-speech/${encodeURIComponent(targetVoice)}`, {
    method: 'POST',
    headers: {
      'xi-api-key': apiKey,
      'Content-Type': 'application/json',
      Accept: 'audio/mpeg',
    },
    body: JSON.stringify({
      text,
      model_id: 'eleven_v3',
      voice_settings: {
        stability: 0.45,
        similarity_boost: 0.8,
        style: 0.35,
      },
    }),
  });

  if (!res.ok) {
    const errText = await res.text().catch(() => '');
    throw new Error(`ElevenLabs HTTP ${res.status}: ${errText.slice(0, 220)}`);
  }

  const arr = await res.arrayBuffer();
  return {
    audioBuffer: Buffer.from(arr),
    ext: 'mp3',
    mimeType: 'audio/mpeg',
    provider: 'elevenlabs',
    modelUsed: 'eleven_v3',
  };
}

function resolveVenvPython(envVar, venvName) {
  const candidates = [
    process.env[envVar],
    venvName === '.venv-tts' || venvName === '.venv-nara' ? '/opt/venv-tts/bin/python' : null,
    path.resolve(config.rootDir, `../../${venvName}/bin/python`),
    path.resolve(config.rootDir, `../${venvName}/bin/python`),
  ].filter(Boolean);
  for (const p of candidates) {
    if (fs.existsSync(p)) return p;
  }
  return null;
}

/**
 * Persistent Warm Local F5-Myanmar-TTS Worker (Apple Silicon MPS / CPU).
 * Gives genuine Burmese zero-shot human voice cloning using the user's cleaned sample!
 */
class WarmF5CloneWorker {
  constructor() {
    this.proc = null;
    this.readyPromise = null;
    this.pending = new Map();
  }

  isAvailable() {
    return Boolean(resolveVenvPython('MYANMAR_TTS_PYTHON', '.venv-myanmar-tts'));
  }

  _ensureStarted() {
    if (this.proc && !this.proc.killed && this.readyPromise) {
      return this.readyPromise;
    }

    const pyBin = resolveVenvPython('MYANMAR_TTS_PYTHON', '.venv-myanmar-tts');
    if (!pyBin) {
      return Promise.reject(new Error('Local F5-Myanmar-TTS environment not available'));
    }

    const workerScript = path.join(config.rootDir, 'src', 'f5_clone_worker.py');
    this.proc = spawn(pyBin, [workerScript], {
      env: { ...process.env, FFMPEG_PATH: config.ffmpegPath },
      stdio: ['pipe', 'pipe', 'pipe'],
    });

    const rl = readline.createInterface({ input: this.proc.stdout });
    this.readyPromise = new Promise((resolve, reject) => {
      const startupTimer = setTimeout(() => {
        reject(new Error('F5-Myanmar-TTS worker startup timed out'));
      }, 90000);

      rl.on('line', (line) => {
        let msg;
        try {
          msg = JSON.parse(line);
        } catch {
          return;
        }
        if (msg.ready) {
          clearTimeout(startupTimer);
          resolve(msg);
          return;
        }
        const entry = this.pending.get(msg.id);
        if (!entry) return;
        this.pending.delete(msg.id);
        if (msg.ok) {
          entry.resolve(msg);
        } else {
          entry.reject(new Error(msg.error || 'F5 voice clone failed'));
        }
      });

      this.proc.on('exit', () => {
        clearTimeout(startupTimer);
        this.proc = null;
        this.readyPromise = null;
        for (const [, entry] of this.pending.entries()) {
          entry.reject(new Error('F5 worker exited unexpectedly'));
        }
        this.pending.clear();
      });
    });

    return this.readyPromise;
  }

  async synthesize({ text, refAudio, refText, speed = 1.0, steps = 22 }) {
    await this._ensureStarted();
    const id = crypto.randomBytes(6).toString('hex');
    const outPath = path.join(os.tmpdir(), `athan_f5_out_${id}.mp3`);

    try {
      await new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          this.pending.delete(id);
          reject(new Error('Voice Clone ထုတ်ချိန် ကျော်လွန်သွားပါသည်။'));
        }, 120000);

        this.pending.set(id, {
          resolve: (res) => {
            clearTimeout(timer);
            resolve(res);
          },
          reject: (err) => {
            clearTimeout(timer);
            reject(err);
          },
        });

        this.proc.stdin.write(
          `${JSON.stringify({ id, text, refAudio, refText, outPath, speed, steps })}\n`,
        );
      });

      const audioBuffer = fs.readFileSync(outPath);
      return {
        audioBuffer,
        ext: 'mp3',
        mimeType: 'audio/mpeg',
        provider: 'local-f5',
        modelUsed: 'F5-Myanmar-TTS (M4 GPU)',
      };
    } finally {
      if (fs.existsSync(outPath)) {
        try {
          fs.unlinkSync(outPath);
        } catch {
          // ignore
        }
      }
    }
  }
}

export const f5Worker = new WarmF5CloneWorker();

/**
 * Persistent Warm Nara Mini v1 ONNX Worker (Apache 2.0 • https://naraaudio.app).
 * Ultra-fast CPU Burmese + English neural TTS with 4 native voices:
 * shoon, thazin, ko-banyar, htet-myat ($0 API cost, commercial-safe!).
 */
const NARA_VOICES = new Set(['shoon', 'thazin', 'ko-banyar', 'htet-myat']);

class WarmNaraWorker {
  constructor() {
    this.proc = null;
    this.readyPromise = null;
    this.pending = new Map();
  }

  _resolvePython() {
    return resolveVenvPython('NARA_TTS_PYTHON', '.venv-nara');
  }

  isAvailable() {
    const pyBin = this._resolvePython();
    const hasModel = fs.existsSync(path.join(config.naraModelDir, 'onnx', 'shoon', 'encoder.onnx'));
    return Boolean(pyBin && hasModel);
  }

  _ensureStarted() {
    if (this.proc && !this.proc.killed && this.readyPromise) {
      return this.readyPromise;
    }

    const pyBin = this._resolvePython();
    if (!pyBin || !this.isAvailable()) {
      return Promise.reject(new Error('Nara Mini v1 ONNX models are not installed on this server'));
    }

    const workerScript = path.join(config.rootDir, 'src', 'nara_worker.py');
    this.proc = spawn(pyBin, [workerScript], {
      env: {
        ...process.env,
        FFMPEG_PATH: config.ffmpegPath,
        NARA_MODEL_DIR: config.naraModelDir,
      },
      stdio: ['pipe', 'pipe', 'pipe'],
    });

    const rl = readline.createInterface({ input: this.proc.stdout });
    this.readyPromise = new Promise((resolve, reject) => {
      const startupTimer = setTimeout(() => {
        reject(new Error('Nara Mini v1 worker startup timed out'));
      }, 30000);

      rl.on('line', (line) => {
        let msg;
        try {
          msg = JSON.parse(line);
        } catch {
          return;
        }
        if (msg.ready) {
          clearTimeout(startupTimer);
          resolve(msg);
          return;
        }
        const entry = this.pending.get(msg.id);
        if (!entry) return;
        this.pending.delete(msg.id);
        if (msg.ok) {
          entry.resolve(msg);
        } else {
          entry.reject(new Error(msg.error || 'Nara Mini v1 synthesis failed'));
        }
      });

      this.proc.on('exit', () => {
        clearTimeout(startupTimer);
        this.proc = null;
        this.readyPromise = null;
        for (const [, entry] of this.pending.entries()) {
          entry.reject(new Error('Nara worker exited unexpectedly'));
        }
        this.pending.clear();
      });
    });

    return this.readyPromise;
  }

  async synthesize({ text, voiceId = 'shoon', mood = 'STORY' }) {
    await this._ensureStarted();
    const id = crypto.randomBytes(6).toString('hex');
    const outPath = path.join(os.tmpdir(), `athan_nara_out_${id}.mp3`);
    const styleInfo = MOOD_STYLES[mood] || MOOD_STYLES.STORY;
    const voice = NARA_VOICES.has(String(voiceId || '').toLowerCase())
      ? String(voiceId).toLowerCase()
      : 'shoon';

    try {
      await new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          this.pending.delete(id);
          reject(new Error('Nara AI အသံထုတ်ချိန် ကျော်လွန်သွားပါသည်။'));
        }, 60000);

        this.pending.set(id, {
          resolve: (res) => {
            clearTimeout(timer);
            resolve(res);
          },
          reject: (err) => {
            clearTimeout(timer);
            reject(err);
          },
        });

        this.proc.stdin.write(
          `${JSON.stringify({ id, text, voice, speed: styleInfo.speedHint || 1.0, outPath })}\n`,
        );
      });

      const audioBuffer = fs.readFileSync(outPath);
      return {
        audioBuffer,
        ext: 'mp3',
        mimeType: 'audio/mpeg',
        provider: 'nara',
        modelUsed: `Nara Mini v1 (${voice})`,
      };
    } finally {
      if (fs.existsSync(outPath)) {
        try {
          fs.unlinkSync(outPath);
        } catch {
          // ignore
        }
      }
    }
  }
}

export const naraWorker = new WarmNaraWorker();

/**
 * Free Real Burmese Neural TTS via Microsoft Edge-TTS with distinct per-voice character
 * pitch/rate/timbre + FFmpeg vocal EQ so every voice in the app sounds genuinely unique!
 */
export async function synthesizeWithEdgeBurmese({ text, voiceId = 'Puck', mood = 'STORY' }) {
  const pyBin = resolveVenvPython('EDGE_TTS_PYTHON', '.venv-tts');
  if (!pyBin) return null;

  const styleInfo = MOOD_STYLES[mood] || MOOD_STYLES.STORY;
  const charProfile = VOICE_CHARACTERS[voiceId] || VOICE_CHARACTERS.Puck;
  const totalRate = Math.max(-25, Math.min(35, charProfile.baseRate + (styleInfo.rateDelta || 0)));
  const totalPitch = Math.max(-22, Math.min(20, charProfile.basePitch + (styleInfo.pitchDelta || 0)));

  const uid = `${Date.now()}_${Math.random().toString(16).slice(2)}`;
  const rawMp3 = path.join(os.tmpdir(), `athan_edge_raw_${uid}.mp3`);
  const polishedMp3 = path.join(os.tmpdir(), `athan_edge_eq_${uid}.mp3`);

  try {
    const pyCode = [
      'import asyncio, sys, edge_tts',
      'text, voice, rate, pitch, out_path = sys.argv[1:6]',
      'async def main():',
      '    comm = edge_tts.Communicate(text=text, voice=voice, rate=rate, pitch=pitch)',
      '    await comm.save(out_path)',
      'asyncio.run(main())',
    ].join('\n');

    await execFileAsync(
      pyBin,
      [
        '-c', pyCode,
        String(text),
        charProfile.edgeVoice,
        formatSigned(totalRate, '%'),
        formatSigned(totalPitch, 'Hz'),
        rawMp3,
      ],
      { timeout: 25000 },
    );

    if (!fs.existsSync(rawMp3) || fs.statSync(rawMp3).size < 200) {
      return null;
    }

    // Apply per-voice vocal character EQ & loudness polish via FFmpeg
    let finalFile = rawMp3;
    try {
      await execFileAsync(config.ffmpegPath, [
        '-y', '-i', rawMp3,
        '-af', `${charProfile.eqFilter},alimiter=limit=0.94`,
        '-ar', '44100', '-ac', '1', '-b:a', '160k',
        polishedMp3,
      ]);
      if (fs.existsSync(polishedMp3) && fs.statSync(polishedMp3).size > 200) {
        finalFile = polishedMp3;
      }
    } catch {
      finalFile = rawMp3;
    }

    const audioBuffer = fs.readFileSync(finalFile);
    return {
      audioBuffer,
      ext: 'mp3',
      mimeType: 'audio/mpeg',
      provider: 'edge-burmese',
      modelUsed: `${charProfile.edgeVoice} (${voiceId})`,
    };
  } catch {
    return null;
  } finally {
    for (const f of [rawMp3, polishedMp3]) {
      if (fs.existsSync(f)) {
        try {
          fs.unlinkSync(f);
        } catch {
          // ignore
        }
      }
    }
  }
}

/**
 * Offline unit-test fallback synthesizer (only used when provider='demo' is explicitly
 * requested in automated tests without a real voice sample).
 */
export async function synthesizeDemoAudio({ text }) {
  const charLen = Math.max(10, String(text || '').trim().length);
  const durationSec = Math.min(18, Math.max(2.5, Number((charLen * 0.09).toFixed(2))));
  const tmpFile = path.join(os.tmpdir(), `athan_demo_${Date.now()}_${Math.random().toString(16).slice(2)}.wav`);

  try {
    await execFileAsync(config.ffmpegPath, [
      '-y',
      '-f', 'lavfi',
      '-i', `aevalsrc=0.18*sin(2*PI*220*t)*(0.5+0.5*sin(2*PI*3.2*t))+0.10*sin(2*PI*330*t)*(0.5+0.5*sin(2*PI*1.7*t)):s=44100:d=${durationSec}`,
      '-af', `afade=t=in:st=0:d=0.15,afade=t=out:st=${Math.max(0.1, durationSec - 0.2).toFixed(2)}:d=0.2`,
      '-ar', '44100',
      '-ac', '1',
      tmpFile,
    ]);
    const audioBuffer = fs.readFileSync(tmpFile);
    return {
      audioBuffer,
      ext: 'wav',
      mimeType: 'audio/wav',
      provider: 'demo',
      modelUsed: 'studio-demo-preview',
    };
  } finally {
    if (fs.existsSync(tmpFile)) {
      try {
        fs.unlinkSync(tmpFile);
      } catch {
        // ignore
      }
    }
  }
}

/**
 * Normalizes Burmese text for multilingual cloud models (e.g., Fish Audio S3 on OpenRouter)
 * so literary spellings and unspaced runs are pronounced much closer to natural spoken Yangon Burmese.
 */
export function normalizeBurmeseForCloudTts(text) {
  return String(text || '')
    .replace(/ကျွန်တော့်/g, 'ကျနော့်')
    .replace(/ကျွန်တော်/g, 'ကျနော်')
    .replace(/ကျွန်မ/g, 'ကျမ')
    .replace(/။/g, '။ ')
    .replace(/၊/g, '၊ ')
    .replace(/\s+/g, ' ')
    .trim();
}

export async function synthesizeWithOpenRouter({
  apiKey,
  text,
  voiceId = 'Puck',
  mood = 'STORY',
  targetSubModel = 'auto',
  clonedVoiceMeta = null,
}) {
  if (!apiKey) throw new Error('OpenRouter API Key မထည့်ရသေးပါ။');
  const styleInfo = MOOD_STYLES[mood] || MOOD_STYLES.STORY;
  const geminiVoices = new Set(['Puck', 'Aoede', 'Charon', 'Kore', 'Fenrir', 'Zephyr', 'Leda', 'Orus']);
  const elevenVoices = new Set(['george', 'sarah', 'adam', 'alice', 'bella', 'bill', 'brian', 'charlie', 'lily', 'roger']);

  const useCloneRef = Boolean(clonedVoiceMeta?.samplePath && fs.existsSync(clonedVoiceMeta.samplePath));
  const cleanRefText = normalizeBurmeseForCloudTts(clonedVoiceMeta?.refText || '');
  const burmeseCloneInstructions =
    'Speak strictly in authentic native Myanmar (Burmese) language with natural Yangon pronunciation, ' +
    'accurate Burmese tones, soft palatalized consonants, and clear syllable pacing. ' +
    `Style: ${styleInfo.promptStyle}. Avoid rolling R sounds or foreign accents.`;

  const inputReferences = useCloneRef
    ? [
        {
          type: 'input_audio',
          input_audio: {
            data: fs.readFileSync(clonedVoiceMeta.samplePath).toString('base64'),
            format: 'wav',
          },
        },
        ...(cleanRefText ? [{ type: 'text', text: cleanRefText }] : []),
      ]
    : null;

  let candidates;
  if (useCloneRef) {
    candidates = [
      {
        model: 'fish-audio/s3-pro',
        format: 'mp3',
        mime: 'audio/mpeg',
        speed: 0.92,
        instructions: burmeseCloneInstructions,
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
      {
        model: 'fish-audio/s3-pro:free',
        format: 'mp3',
        mime: 'audio/mpeg',
        speed: 0.92,
        instructions: burmeseCloneInstructions,
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
      {
        model: 'fish-audio/s2.1-pro-free:free',
        format: 'mp3',
        mime: 'audio/mpeg',
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
    ];
  } else if (targetSubModel === 'elevenlabs') {
    const elVoice = elevenVoices.has(String(voiceId).toLowerCase()) ? String(voiceId).toLowerCase() : 'sarah';
    candidates = [
      { model: 'elevenlabs/eleven-v4', voice: elVoice, format: 'mp3', mime: 'audio/mpeg' },
      {
        model: 'fish-audio/s3-pro:free',
        format: 'mp3',
        mime: 'audio/mpeg',
        speed: 0.92,
        instructions: burmeseCloneInstructions,
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
    ];
  } else if (targetSubModel === 'gemini' || geminiVoices.has(voiceId)) {
    const gVoice = geminiVoices.has(voiceId) ? voiceId : 'Puck';
    candidates = [
      {
        model: 'google/gemini-3.8-flash-tts',
        voice: gVoice,
        instructions: styleInfo.promptStyle,
        format: 'wav',
        mime: 'audio/wav',
      },
      {
        model: 'google/gemini-3.8-flash-lite-tts',
        voice: gVoice,
        instructions: styleInfo.promptStyle,
        format: 'wav',
        mime: 'audio/wav',
      },
      {
        model: 'fish-audio/s3-pro:free',
        format: 'mp3',
        mime: 'audio/mpeg',
        speed: 0.92,
        instructions: burmeseCloneInstructions,
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
    ];
  } else {
    candidates = [
      {
        model: 'fish-audio/s3-pro',
        format: 'mp3',
        mime: 'audio/mpeg',
        speed: 0.92,
        instructions: burmeseCloneInstructions,
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
      {
        model: 'fish-audio/s3-pro:free',
        format: 'mp3',
        mime: 'audio/mpeg',
        speed: 0.92,
        instructions: burmeseCloneInstructions,
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
      {
        model: 'fish-audio/s2.1-pro-free:free',
        format: 'mp3',
        mime: 'audio/mpeg',
        spokenInput: normalizeBurmeseForCloudTts(text),
      },
    ];
  }

  let lastError = null;
  for (const c of candidates) {
    const payload = {
      model: c.model,
      input: c.spokenInput || text,
      response_format: c.format,
    };
    if (c.voice) payload.voice = c.voice;
    if (c.speed) payload.speed = c.speed;
    if (c.instructions) payload.instructions = c.instructions;
    if (inputReferences) payload.input_references = inputReferences;

    const res = await fetch('https://openrouter.ai/api/v1/audio/speech', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
        'HTTP-Referer': config.publicBaseUrl || 'https://athan-studio.onrender.com',
        'X-Title': 'Athan Studio Myanmar TTS',
      },
      body: JSON.stringify(payload),
    });

    if (res.ok) {
      const arr = await res.arrayBuffer();
      const respMime = (res.headers.get('content-type') || c.mime).split(';')[0].trim();
      const ext = respMime.includes('wav') ? 'wav' : 'mp3';
      return {
        audioBuffer: Buffer.from(arr),
        ext,
        mimeType: respMime.startsWith('audio/') ? respMime : c.mime,
        provider: 'openrouter',
        modelUsed: c.model,
      };
    }

    const errText = await res.text().catch(() => '');
    console.error('[OpenRouter TTS]', { model: c.model, clone: useCloneRef, status: res.status, detail: errText.slice(0, 180) });
    if (res.status === 401) {
      throw Object.assign(
        new Error('OpenRouter API Key မမှန်ကန်ပါ (HTTP 401) — Key အသစ် ပြန်စစ်ပေးပါ။'),
        { statusCode: 401 },
      );
    }
    lastError = new Error(`OpenRouter (${c.model}) HTTP ${res.status}: ${errText.slice(0, 220)}`);
    if (![400, 402, 403, 404, 429, 500, 502, 503].includes(res.status)) {
      break;
    }
  }

  throw lastError || new Error('OpenRouter TTS synthesis failed');
}

export async function routePaidSynthesis({
  provider,
  text,
  voiceId,
  mood,
  clonedVoiceMeta = null,
  transientByokKey = '',
}) {
  const requested = (provider || config.defaultPaidProvider || 'openrouter').toLowerCase();
  const styleInfo = MOOD_STYLES[mood] || MOOD_STYLES.STORY;
  const openrouterKey = config.keys.openrouter || (requested === 'openrouter' ? transientByokKey : '');
  const fishKey = config.keys.fish || (requested === 'fish' ? transientByokKey : '');
  const elevenKey = config.keys.elevenlabs || (requested === 'elevenlabs' ? transientByokKey : '');
  const geminiKey = config.keys.gemini || (requested === 'gemini' ? transientByokKey : '');

  // 1. Cloned Voice synthesis path (Gemini 3.8 Native -> OpenRouter -> Fish Audio -> ElevenLabs -> Local M4 F5 -> Edge Burmese)
  if (clonedVoiceMeta) {
    if (requested === 'gemini') {
      if (!geminiKey) {
        throw Object.assign(
          new Error('ဒီ Gemini 3.8 Voice Clone ကို သုံးရန် Gemini API Key ထည့်ပေးဖို့ လိုအပ်ပါသည်။'),
          { statusCode: 400 },
        );
      }
      return synthesizeWithGemini({ apiKey: geminiKey, text, voiceId, mood });
    }
    if (requested === 'openrouter') {
      if (!openrouterKey) {
        throw Object.assign(
          new Error('ဒီ OpenRouter Voice Clone ကို သုံးရန် OpenRouter API Key ထည့်ပေးဖို့ လိုအပ်ပါသည်။'),
          { statusCode: 400 },
        );
      }
      return synthesizeWithOpenRouter({
        apiKey: openrouterKey,
        text,
        voiceId,
        mood,
        clonedVoiceMeta,
      });
    }
    if (requested === 'fish') {
      if (!fishKey) {
        throw Object.assign(
          new Error('ဒီ Fish Audio Voice Clone ကို သုံးရန် Fish Audio API Key ထည့်ပေးဖို့ လိုအပ်ပါသည်။'),
          { statusCode: 400 },
        );
      }
      return synthesizeWithFishAudio({ apiKey: fishKey, text, voiceId, clonedVoiceMeta });
    }
    if (requested === 'elevenlabs') {
      if (!elevenKey) {
        throw Object.assign(
          new Error('ဒီ ElevenLabs Voice Clone ကို သုံးရန် ElevenLabs API Key ထည့်ပေးဖို့ လိုအပ်ပါသည်။'),
          { statusCode: 400 },
        );
      }
      return synthesizeWithElevenLabs({ apiKey: elevenKey, text, voiceId });
    }
    if (clonedVoiceMeta.samplePath && fs.existsSync(clonedVoiceMeta.samplePath) && f5Worker.isAvailable()) {
      return f5Worker.synthesize({
        text,
        refAudio: clonedVoiceMeta.samplePath,
        refText: clonedVoiceMeta.refText || '',
        speed: Math.min(1.04, Math.max(0.90, (styleInfo.speedHint || 1.0) * 0.94)),
        steps: 30,
      });
    }
    // Never fall back to wordless beep for a user's cloned voice; speak real Burmese!
    const edgeAudio = await synthesizeWithEdgeBurmese({ text, voiceId: 'Puck', mood });
    if (edgeAudio) return edgeAudio;
  }

  // 2. Preset Voice synthesis path
  if ((requested === 'nara' || NARA_VOICES.has(String(voiceId || '').toLowerCase())) && naraWorker.isAvailable()) {
    return naraWorker.synthesize({ text, voiceId, mood });
  }
  if (requested === 'openrouter' && openrouterKey) {
    return synthesizeWithOpenRouter({ apiKey: openrouterKey, text, voiceId, mood });
  }
  if (requested === 'fish' && fishKey) {
    return synthesizeWithFishAudio({ apiKey: fishKey, text, voiceId });
  }
  if (requested === 'elevenlabs' && elevenKey) {
    return synthesizeWithElevenLabs({ apiKey: elevenKey, text, voiceId });
  }
  if (requested === 'gemini' && geminiKey) {
    return synthesizeWithGemini({ apiKey: geminiKey, text, voiceId, mood });
  }

  // If server has OPENROUTER_API_KEY configured, route ANY preset voice (Gemini/ElevenLabs/Fish) through OpenRouter!
  if (requested !== 'demo') {
    if (config.keys.openrouter) {
      return synthesizeWithOpenRouter({
        apiKey: config.keys.openrouter,
        text,
        voiceId,
        mood,
        targetSubModel: requested,
      });
    }
    if (config.keys.gemini) {
      return synthesizeWithGemini({ apiKey: config.keys.gemini, text, voiceId: 'Puck', mood });
    }
    if (config.keys.fish) {
      return synthesizeWithFishAudio({ apiKey: config.keys.fish, text, voiceId });
    }
    if (config.keys.elevenlabs) {
      return synthesizeWithElevenLabs({ apiKey: config.keys.elevenlabs, text, voiceId });
    }
    const edgeAudio = await synthesizeWithEdgeBurmese({ text, voiceId, mood });
    if (edgeAudio) return edgeAudio;
  }

  return synthesizeDemoAudio({ text, mood });
}

export async function createClonedVoiceOnProvider({
  provider,
  name,
  sampleBuffer,
  sampleFilename,
  mimeType = 'audio/wav',
  consentBuffer = null,
  consentMimeType = 'audio/wav',
  refText = '',
  transientByokKey = '',
}) {
  const chosen = (
    provider ||
    (config.keys.gemini
      ? 'gemini'
      : config.keys.openrouter
        ? 'openrouter'
        : config.keys.fish
          ? 'fish'
          : config.keys.elevenlabs
            ? 'elevenlabs'
            : 'local-f5')
  ).toLowerCase();
  const geminiKey = config.keys.gemini || (chosen === 'gemini' ? transientByokKey : '');
  const openrouterKey = config.keys.openrouter || (chosen === 'openrouter' ? transientByokKey : '');
  const fishKey = config.keys.fish || (chosen === 'fish' ? transientByokKey : '');
  const elevenKey = config.keys.elevenlabs || (chosen === 'elevenlabs' ? transientByokKey : '');

  if (chosen === 'gemini') {
    if (!geminiKey) {
      throw Object.assign(
        new Error(
          'Gemini 3.8 Native Burmese Voice Clone လုပ်ရန် Gemini API Key အရင်ထည့်ပေးပါ (aistudio.google.com/apikey)။',
        ),
        { statusCode: 400 },
      );
    }
    if (!consentBuffer || !consentBuffer.length) {
      throw Object.assign(
        new Error(
          'Gemini 3.8 Voice Clone အတွက် ခွင့်ပြုချက်အသံ (Consent Audio — 5s) ကိုပါ Mic ဖြင့် ဖမ်းပေးပါ။',
        ),
        { statusCode: 400 },
      );
    }
    const res = await fetch('https://generativelanguage.googleapis.com/v1beta/voices', {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'x-goog-api-key': geminiKey,
      },
      body: JSON.stringify({
        store: true,
        voice: {
          model: 'gemini-3.8-flash-tts',
          type: 'replicated',
          display_name: name,
          replicated: {
            source_audio: {
              mime_type: mimeType || 'audio/wav',
              data: Buffer.from(sampleBuffer).toString('base64'),
            },
            consent_audio: {
              mime_type: consentMimeType || 'audio/wav',
              data: Buffer.from(consentBuffer).toString('base64'),
            },
          },
        },
      }),
    });
    if (!res.ok) {
      const errText = await res.text().catch(() => '');
      console.error('[Gemini /v1beta/voices]', { status: res.status, detail: errText.slice(0, 260) });
      const needsPaidTier = /Paid Quota Tier|Free Quota Tier|billing/i.test(errText);
      const hint = needsPaidTier
        ? 'Gemini 3.8 Voice Clone သုံးရန် Google AI Studio မှာ Paid Tier 1 (Billing ချိတ်ရန်) လိုအပ်ပါသည် — လက်ရှိ Key က Free Tier ဖြစ်နေပါတယ် (https://aistudio.google.com/rate-limit)။'
        : res.status === 401 || res.status === 403
          ? 'Gemini API Key မမှန်ကန်ပါ သို့မဟုတ် Voice Replication ခွင့်ပြုချက် မရသေးပါ။'
          : `Gemini 3.8 Voice Clone HTTP ${res.status}: ${errText.slice(0, 220)}`;
      const mappedStatus = [400, 401, 402, 403, 429].includes(res.status) ? res.status : 400;
      throw Object.assign(new Error(hint), { statusCode: mappedStatus });
    }
    const data = await res.json();
    const externalId = data.id || data.voice?.id || data.key || data.voice?.key;
    if (!externalId) {
      throw Object.assign(new Error('Gemini 3.8 မှ Replicated Voice ID ပြန်မရပါ။'), { statusCode: 502 });
    }
    return {
      provider: 'gemini',
      externalVoiceId: externalId,
      status: 'ready_gemini_native',
    };
  }

  if (chosen === 'openrouter') {
    if (!openrouterKey) {
      throw Object.assign(
        new Error(
          'OpenRouter Voice Clone လုပ်ရန် OpenRouter API Key အရင်ထည့်ပေးပါ (openrouter.ai/keys)။',
        ),
        { statusCode: 400 },
      );
    }
    const keyCheck = await fetch('https://openrouter.ai/api/v1/key', {
      headers: { Authorization: `Bearer ${openrouterKey}` },
    }).catch(() => null);
    if (keyCheck && keyCheck.status === 401) {
      throw Object.assign(
        new Error('OpenRouter API Key မမှန်ကန်ပါ (HTTP 401) — Key အသစ် ပြန်စစ်ပေးပါ။'),
        { statusCode: 401 },
      );
    }
    return {
      provider: 'openrouter',
      externalVoiceId: 'openrouter_ref',
      status: 'ready_openrouter_clone',
    };
  }

  if (chosen === 'fish') {
    if (!fishKey) {
      throw Object.assign(
        new Error(
          'Fish Audio Voice Clone လုပ်ရန် Fish Audio API Key အရင်ထည့်ပေးပါ — "Key သွားယူမယ် ↗" (fish.audio/app/developers/api-keys) မှ အခမဲ့ Key ယူပြီး ထည့်နိုင်ပါသည်။',
        ),
        { statusCode: 400 },
      );
    }
    const form = new FormData();
    form.append('visibility', 'private');
    form.append('type', 'tts');
    form.append('title', name);
    form.append('train_mode', 'fast');
    form.append('enhance_audio_quality', 'true');
    if (refText && refText.trim().length > 0) {
      form.append('texts', refText.trim());
    }
    form.append('voices', new Blob([sampleBuffer], { type: mimeType }), sampleFilename || 'sample.wav');

    const res = await fetch('https://api.fish.audio/model', {
      method: 'POST',
      headers: { Authorization: `Bearer ${fishKey}` },
      body: form,
    });
    if (res.ok) {
      const data = await res.json();
      const externalId = data._id || data.id;
      if (externalId) {
        return {
          provider: 'fish',
          externalVoiceId: externalId,
          status: 'ready',
        };
      }
    }

    const errText = await res.text().catch(() => '');
    console.error('[Fish Audio /model]', { status: res.status, detail: errText.slice(0, 240) });

    if (res.status === 401) {
      throw Object.assign(
        new Error('Fish Audio API Key မမှန်ကန်ပါ (HTTP 401) — Key အသစ် ပြန်စစ်ပေးပါ။'),
        { statusCode: 401 },
      );
    }

    // 403 (api_key_scope_forbidden: missing models:write), 402 (free $0 balance), or 400/422
    // ALREADY prove Fish Audio authenticated the key (invalid keys always return 401).
    // Seamlessly activate Fish Audio Zero-Shot Inline Reference Cloning on /v1/tts (MessagePack),
    // which works with TTS-scoped keys AND $0 s3-pro-free without needing models:write or wallet:read!
    if ([400, 402, 403, 422, 429].includes(res.status)) {
      return {
        provider: 'fish',
        externalVoiceId: 'inline_ref',
        status: 'ready_fish_inline',
      };
    }

    throw Object.assign(
      new Error(`Fish Audio Voice Clone HTTP ${res.status}: ${errText.slice(0, 220)}`),
      { statusCode: 502 },
    );
  }

  if (chosen === 'elevenlabs') {
    if (!elevenKey) {
      throw Object.assign(
        new Error(
          'ElevenLabs Voice Clone လုပ်ရန် ElevenLabs API Key အရင်ထည့်ပေးပါ — "Key သွားယူမယ် ↗" မှ Key ယူပြီး ထည့်နိုင်ပါသည်။',
        ),
        { statusCode: 400 },
      );
    }
    const form = new FormData();
    form.append('name', name);
    form.append('description', 'Cloned via Athan Studio Myanmar App');
    form.append('files', new Blob([sampleBuffer], { type: mimeType }), sampleFilename || 'sample.wav');

    const res = await fetch('https://api.elevenlabs.io/v1/voices/add', {
      method: 'POST',
      headers: { 'xi-api-key': elevenKey },
      body: form,
    });
    if (!res.ok) {
      const errText = await res.text().catch(() => '');
      throw Object.assign(
        new Error(`ElevenLabs Voice Clone HTTP ${res.status}: ${errText.slice(0, 220)}`),
        { statusCode: res.status === 401 || res.status === 402 ? res.status : 502 },
      );
    }
    const data = await res.json();
    return {
      provider: 'elevenlabs',
      externalVoiceId: data.voice_id,
      status: 'ready',
    };
  }

  // Real local M4 GPU Burmese Zero-Shot Cloning via F5-Myanmar-TTS!
  if (chosen !== 'demo' && f5Worker.isAvailable()) {
    return {
      provider: 'local-f5',
      externalVoiceId: `f5_clone_${Date.now()}`,
      status: 'ready_local_f5',
    };
  }

  if (chosen === 'local-f5') {
    throw Object.assign(
      new Error(
        'Cloud Server ပေါ်တွင် Local F5 GPU မရှိပါ — "Fish Audio" (Free Tier Key) သို့မဟုတ် "ElevenLabs" ကို ရွေးချယ်ပြီး Voice Clone လုပ်ပေးပါ။',
      ),
      { statusCode: 400 },
    );
  }

  return {
    provider: 'demo',
    externalVoiceId: `demo_clone_${Date.now()}`,
    status: 'demo_ready',
  };
}
