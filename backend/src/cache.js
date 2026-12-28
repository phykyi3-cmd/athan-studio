import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { config, ensureStorageDirs } from './config.js';

const CACHE_SCHEMA_VERSION = 'v7';

export function computeAudioCacheKey({ text, provider, voiceId, mood, speed = 1.0 }) {
  const normalized = JSON.stringify({
    v: CACHE_SCHEMA_VERSION,
    text: String(text || '').trim().replace(/\s+/g, ' '),
    provider: String(provider || 'gemini').toLowerCase(),
    voiceId: String(voiceId || 'Puck'),
    mood: String(mood || 'STORY').toUpperCase(),
    speed: Number(speed || 1.0).toFixed(2),
  });
  return crypto.createHash('sha256').update(normalized).digest('hex');
}

export class AudioCache {
  constructor(cacheDir = config.cacheDir) {
    this.cacheDir = cacheDir;
    ensureStorageDirs();
  }

  _metaPath(key) {
    return path.join(this.cacheDir, `${key}.json`);
  }

  get(key) {
    const metaFile = this._metaPath(key);
    if (!fs.existsSync(metaFile)) return null;

    try {
      const meta = JSON.parse(fs.readFileSync(metaFile, 'utf8'));
      const ageHours = (Date.now() - meta.createdAtMs) / (1000 * 60 * 60);
      if (ageHours > config.cacheTtlHours) {
        this.delete(key, meta.audioFilename);
        return null;
      }
      const audioFile = path.join(this.cacheDir, meta.audioFilename);
      if (!fs.existsSync(audioFile)) return null;
      return {
        ...meta,
        audioPath: audioFile,
      };
    } catch {
      return null;
    }
  }

  set(key, { audioBuffer, ext = 'wav', mimeType = 'audio/wav', durationSec = 0, srtContent = '', provider, voiceId, mood }) {
    fs.mkdirSync(this.cacheDir, { recursive: true });
    const audioFilename = `${key}.${ext}`;
    const audioPath = path.join(this.cacheDir, audioFilename);
    const srtFilename = `${key}.srt`;
    const srtPath = path.join(this.cacheDir, srtFilename);

    fs.writeFileSync(audioPath, audioBuffer);
    fs.writeFileSync(srtPath, srtContent || '', 'utf8');

    const meta = {
      key,
      audioFilename,
      srtFilename,
      mimeType,
      durationSec,
      provider,
      voiceId,
      mood,
      createdAtMs: Date.now(),
    };
    fs.writeFileSync(this._metaPath(key), JSON.stringify(meta, null, 2), 'utf8');
    return { ...meta, audioPath, srtPath };
  }

  delete(key, audioFilename) {
    const files = [
      this._metaPath(key),
      audioFilename ? path.join(this.cacheDir, audioFilename) : null,
      path.join(this.cacheDir, `${key}.srt`),
    ].filter(Boolean);
    for (const f of files) {
      if (fs.existsSync(f)) {
        try {
          fs.unlinkSync(f);
        } catch {
          // Ignore cleanup errors
        }
      }
    }
  }
}
