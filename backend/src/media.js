import { execFile } from 'node:child_process';
import fs from 'node:fs';
import path from 'node:path';
import { promisify } from 'node:util';
import { config } from './config.js';

const execFileAsync = promisify(execFile);

export async function probeAudioDurationSec(audioPath) {
  try {
    const { stdout } = await execFileAsync(config.ffprobePath, [
      '-v', 'error',
      '-show_entries', 'format=duration',
      '-of', 'default=noprint_wrappers=1:nokey=1',
      audioPath,
    ]);
    const dur = Number.parseFloat(stdout.trim());
    if (Number.isFinite(dur) && dur > 0) return Number(dur.toFixed(2));
  } catch {
    // Fallback below
  }
  return 3.0;
}

function resolveAsrGeminiKey() {
  if (config.keys.gemini) return config.keys.gemini;
  const parentEnv = path.resolve(config.rootDir, '../../.env.local');
  if (fs.existsSync(parentEnv)) {
    try {
      const lines = fs.readFileSync(parentEnv, 'utf8').split(/\r?\n/);
      for (const ln of lines) {
        if (ln.startsWith('GEMINI_API_KEY=')) {
          const val = ln.slice('GEMINI_API_KEY='.length).trim();
          if (val.length > 10) return val;
        }
      }
    } catch {
      // ignore
    }
  }
  return '';
}

/**
 * Automatically transcribes the exact spoken Burmese words in a cleaned reference voice clip
 * (converting any spoken English loanwords into Myanmar phonetic script so F5-Myanmar-TTS
 * aligns 100% syllable-for-syllable with the reference audio!).
 */
export async function transcribeBurmeseReference(audioPath) {
  const apiKey = resolveAsrGeminiKey();
  if (!apiKey || !audioPath || !fs.existsSync(audioPath)) return '';

  try {
    const audioB64 = fs.readFileSync(audioPath).toString('base64');
    const ext = path.extname(audioPath).toLowerCase();
    const mimeType = ext === '.mp3' ? 'audio/mpeg' : ext === '.m4a' ? 'audio/mp4' : 'audio/wav';

    const models = ['gemini-3.5-flash-lite'];
    for (const model of models) {
      const res = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,
        {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            'x-goog-api-key': apiKey,
          },
          signal: AbortSignal.timeout(25000),
          body: JSON.stringify({
            contents: [
              {
                parts: [
                  {
                    text:
                      'Transcribe ONLY the complete, clearly spoken Myanmar words in this audio into standard Myanmar Unicode script with natural spaces between phrases. ' +
                      'Spell common Burmese words accurately (e.g., မင်္ဂလာပါ ခင်ဗျာ၊ ကျွန်တော့်ရဲ့ ကိုယ်ပိုင် အသံနမူနာ ဖြစ်ပါတယ်။ အသံ စတူဒီယိုမှာ စမ်းသပ်နေပါတယ်။). ' +
                      'STRICT RULE: Output ZERO English/Latin letters; write any spoken English word phonetically in Myanmar script (e.g. "studio" -> "စတူဒီယို"). ' +
                      'Drop any half-cut syllable at the very end. Output ONLY the clean Myanmar transcript with no quotes or explanation.',
                  },
                  {
                    inline_data: {
                      mime_type: mimeType,
                      data: audioB64,
                    },
                  },
                ],
              },
            ],
            generationConfig: { temperature: 0.0 },
          }),
        },
      );

      if (!res.ok) continue;
      const json = await res.json();
      const text = json?.candidates?.[0]?.content?.parts
        ?.map((p) => p.text || '')
        .join(' ')
        .replace(/["'`\r\n]+/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
      if (text) return text;
    }
    return '';
  } catch {
    return '';
  }
}

/**
 * Studio Voice Sample Cleanup Filter (FFmpeg Denoise + De-Mud + Presence Clarity + Loudness Normalize).
 * Trims to optimal <= 6.2s clean speech for F5-Myanmar-TTS so alignment never drifts!
 */
export async function cleanVoiceSample({
  inputPath,
  outputWavPath,
  outputPreviewMp3Path = null,
  strength = 'studio',
  maxSeconds = 6.2,
}) {
  const filterChains = {
    light: [
      'highpass=f=80',
      'afftdn=nf=-28:tn=1',
      'equalizer=f=320:width_type=o:width=1.0:g=-1.5',
      'equalizer=f=3200:width_type=o:width=1.2:g=1.8',
      'silenceremove=start_periods=1:start_threshold=-40dB:start_silence=0.06',
      'loudnorm=I=-16:TP=-1.5:LRA=9',
    ].join(','),
    studio: [
      'highpass=f=90',
      'lowpass=f=11000',
      'afftdn=nf=-23:tn=1',
      'equalizer=f=150:width_type=o:width=1.0:g=2.0',
      'equalizer=f=350:width_type=o:width=1.1:g=-2.4',
      'equalizer=f=3200:width_type=o:width=1.2:g=2.6',
      'acompressor=threshold=-18dB:ratio=2.8:attack=6:release=90',
      'silenceremove=start_periods=1:start_threshold=-38dB:start_silence=0.06',
      'areverse,silenceremove=start_periods=1:start_threshold=-38dB:start_silence=0.08,areverse',
      'loudnorm=I=-16:TP=-1.5:LRA=9',
    ].join(','),
    strong: [
      'highpass=f=105',
      'lowpass=f=9500',
      'afftdn=nf=-18:tn=1',
      'afftdn=nf=-26:tn=1',
      'equalizer=f=360:width_type=o:width=1.2:g=-3.0',
      'equalizer=f=3400:width_type=o:width=1.2:g=3.0',
      'acompressor=threshold=-17dB:ratio=3.2:attack=5:release=85',
      'silenceremove=start_periods=1:start_threshold=-36dB:start_silence=0.06',
      'areverse,silenceremove=start_periods=1:start_threshold=-36dB:start_silence=0.08,areverse',
      'loudnorm=I=-16:TP=-1.5:LRA=8',
    ].join(','),
  };

  const af = filterChains[strength] || filterChains.studio;
  fs.mkdirSync(path.dirname(outputWavPath), { recursive: true });
  const tmpWavPath = `${outputWavPath}.${Date.now()}.tmp.wav`;

  await execFileAsync(config.ffmpegPath, [
    '-y',
    '-i', inputPath,
    '-af', af,
    '-t', String(maxSeconds),
    '-ar', '24000',
    '-ac', '1',
    tmpWavPath,
  ]);
  fs.renameSync(tmpWavPath, outputWavPath);

  if (outputPreviewMp3Path) {
    fs.mkdirSync(path.dirname(outputPreviewMp3Path), { recursive: true });
    await execFileAsync(config.ffmpegPath, [
      '-y',
      '-i', outputWavPath,
      '-ar', '44100',
      '-ac', '1',
      '-b:a', '160k',
      outputPreviewMp3Path,
    ]);
  }

  const durationSec = await probeAudioDurationSec(outputWavPath);
  return { outputWavPath, outputPreviewMp3Path, durationSec, strength };
}

function formatSrtTime(sec) {
  const clamped = Math.max(0, sec);
  const hours = Math.floor(clamped / 3600);
  const mins = Math.floor((clamped % 3600) / 60);
  const secs = Math.floor(clamped % 60);
  const ms = Math.round((clamped - Math.floor(clamped)) * 1000);
  return `${String(hours).padStart(2, '0')}:${String(mins).padStart(2, '0')}:${String(secs).padStart(2, '0')},${String(ms).padStart(3, '0')}`;
}

export function generateBurmeseSrt(text, totalDurationSec) {
  const raw = String(text || '').trim();
  if (!raw) return '';

  const roughSegments = raw
    .split(/(?<=[။?!\n])/)
    .map((s) => s.trim())
    .filter(Boolean);

  const chunks = [];
  for (const seg of roughSegments) {
    if (seg.length <= 52) {
      chunks.push(seg);
      continue;
    }
    const sub = seg.split(/(?<=[၊,])/).map((s) => s.trim()).filter(Boolean);
    for (const part of sub) {
      if (part.length <= 52) {
        chunks.push(part);
      } else {
        for (let i = 0; i < part.length; i += 44) {
          chunks.push(part.slice(i, i + 44).trim());
        }
      }
    }
  }

  if (chunks.length === 0) return '';
  const totalWeight = chunks.reduce((acc, c) => acc + Math.max(4, c.length), 0);
  let cursor = 0;

  return chunks
    .map((chunk, idx) => {
      const share = (Math.max(4, chunk.length) / totalWeight) * totalDurationSec;
      const start = cursor;
      const end = idx === chunks.length - 1 ? totalDurationSec : Math.min(totalDurationSec, cursor + share);
      cursor = end;
      return `${idx + 1}\n${formatSrtTime(start)} --> ${formatSrtTime(end)}\n${chunk}\n`;
    })
    .join('\n');
}
