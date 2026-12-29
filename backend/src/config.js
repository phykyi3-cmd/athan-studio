import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import dotenv from 'dotenv';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const ROOT_DIR = path.resolve(__dirname, '..');

dotenv.config({ path: path.join(ROOT_DIR, '.env') });

function resolveBinary(envVar, fallbackName) {
  if (process.env[envVar] && fs.existsSync(process.env[envVar])) {
    return process.env[envVar];
  }
  const homeBin = path.join(os.homedir(), 'bin', fallbackName);
  if (fs.existsSync(homeBin)) {
    return homeBin;
  }
  return fallbackName;
}

const STORAGE_DIR = process.env.ATHAN_STORAGE_DIR
  ? path.resolve(process.env.ATHAN_STORAGE_DIR)
  : path.join(ROOT_DIR, 'storage');

export const config = {
  rootDir: ROOT_DIR,
  port: Number(process.env.PORT || 8799),
  host: process.env.HOST || '0.0.0.0',
  publicBaseUrl: (process.env.PUBLIC_BASE_URL || `http://localhost:${process.env.PORT || 8799}`).replace(/\/$/, ''),
  adminSecret: process.env.ADMIN_SECRET || 'athan-admin-dev-secret',

  // Server-only Paid API keys (NEVER sent to mobile clients)
  keys: {
    openrouter: (process.env.OPENROUTER_API_KEY || '').trim(),
    gemini: (process.env.GEMINI_API_KEY || '').trim(),
    fish: (process.env.FISH_AUDIO_API_KEY || '').trim(),
    elevenlabs: (process.env.ELEVENLABS_API_KEY || '').trim(),
  },
  defaultPaidProvider: (process.env.DEFAULT_PAID_PROVIDER || 'openrouter').trim().toLowerCase(),

  // Queue & Cache Controls
  maxConcurrentJobs: Math.max(1, Number(process.env.MAX_CONCURRENT_JOBS || 3)),
  queueMaxLength: Math.max(10, Number(process.env.QUEUE_MAX_LENGTH || 100)),
  cacheTtlHours: Math.max(1, Number(process.env.CACHE_TTL_HOURS || 168)),
  cacheHitCreditDiscount: Math.min(1, Math.max(0, Number(process.env.CACHE_HIT_CREDIT_DISCOUNT ?? 0))),

  // Quota Controls (commercial protection ON by default; set UNLIMITED_TESTING_MODE=true for local dev)
  unlimitedTestingMode: String(process.env.UNLIMITED_TESTING_MODE || 'false').toLowerCase() === 'true',
  freeDailyChars: Math.max(100, Number(process.env.FREE_DAILY_CHARS || 1000)),
  proSignupBonusCredits: Math.max(0, Number(process.env.PRO_SIGNUP_BONUS_CREDITS || 2500)),
  voiceCloneCreditCost: Math.max(0, Number(process.env.VOICE_CLONE_CREDIT_COST || 500)),

  // Storage & Static Web PWA Directories
  storageDir: STORAGE_DIR,
  cacheDir: path.join(STORAGE_DIR, 'cache'),
  outputsDir: path.join(STORAGE_DIR, 'outputs'),
  uploadsDir: path.join(STORAGE_DIR, 'uploads'),
  dbPath: path.join(STORAGE_DIR, 'db.json'),
  naraModelDir: process.env.NARA_MODEL_DIR
    ? path.resolve(process.env.NARA_MODEL_DIR)
    : path.join(ROOT_DIR, 'models', 'nara-mini-v1'),
  webDistDir: process.env.WEB_DIST_DIR
    ? path.resolve(process.env.WEB_DIST_DIR)
    : path.resolve(ROOT_DIR, '../app/build/web'),

  // Binaries
  ffmpegPath: resolveBinary('FFMPEG_PATH', 'ffmpeg'),
  ffprobePath: resolveBinary('FFPROBE_PATH', 'ffprobe'),
};

export function ensureStorageDirs() {
  for (const dir of [config.storageDir, config.cacheDir, config.outputsDir, config.uploadsDir]) {
    fs.mkdirSync(dir, { recursive: true });
  }
}

export function getAvailablePaidProviders() {
  const naraReady = fs.existsSync(path.join(config.naraModelDir, 'onnx', 'shoon', 'encoder.onnx'));
  return {
    nara: naraReady,
    openrouter: Boolean(config.keys.openrouter),
    gemini: Boolean(config.keys.gemini),
    fish: Boolean(config.keys.fish),
    elevenlabs: Boolean(config.keys.elevenlabs),
    demo: true,
  };
}
