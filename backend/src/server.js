import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import cors from 'cors';
import express from 'express';
import rateLimit from 'express-rate-limit';
import multer from 'multer';
import { AudioCache, computeAudioCacheKey } from './cache.js';
import { config, ensureStorageDirs, getAvailablePaidProviders } from './config.js';
import { cleanVoiceSample, generateBurmeseSrt, probeAudioDurationSec, transcribeBurmeseReference } from './media.js';
import { createClonedVoiceOnProvider, MOOD_STYLES, PRESET_VOICES, routePaidSynthesis } from './providers.js';
import { PriorityJobQueue } from './queue.js';
import { Store } from './store.js';

export function createApp({
  store = new Store(),
  cache = new AudioCache(),
  queue = new PriorityJobQueue(),
  outputsDir = config.outputsDir,
  uploadsDir = config.uploadsDir,
} = {}) {
  ensureStorageDirs();
  fs.mkdirSync(cache.cacheDir, { recursive: true });
  fs.mkdirSync(outputsDir, { recursive: true });
  fs.mkdirSync(uploadsDir, { recursive: true });

  const app = express();
  app.set('trust proxy', 1);
  app.use(cors());
  app.use(express.json({ limit: '4mb' }));

  function resolveBaseUrl(req) {
    const xfProto = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim();
    const proto = xfProto || req.protocol || 'http';
    const host = req.headers['x-forwarded-host'] || req.get('host');
    return `${proto}://${host}`;
  }

  const upload = multer({
    storage: multer.memoryStorage(),
    limits: { fileSize: 15 * 1024 * 1024 },
  });

  const apiLimiter = rateLimit({
    windowMs: 60 * 1000,
    max: 90,
    standardHeaders: true,
    legacyHeaders: false,
    message: { error: 'တောင်းဆိုမှု အရမ်းများနေပါတယ်။ ခဏစောင့်ပြီး ပြန်ကြိုးစားပေးပါ။' },
  });
  app.use('/api/', apiLimiter);

  // Serve cached audio, SRT files, and cleaned voice previews
  app.use('/media/cache', express.static(cache.cacheDir));
  app.use('/media/outputs', express.static(outputsDir));
  app.use('/media/uploads', express.static(uploadsDir));

  function requireAuth(req, res, next) {
    const authHeader = req.headers.authorization || '';
    const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7).trim() : '';
    const user = store.getUserByToken(token);
    if (!user) {
      return res.status(401).json({ error: 'အကောင့်ဝင်ရောက်မှု မရှိသေးပါ (Unauthorized)။' });
    }
    req.user = user;
    next();
  }

  function requireAdmin(req, res, next) {
    const secret = req.headers['x-admin-secret'] || '';
    if (secret !== config.adminSecret) {
      return res.status(403).json({ error: 'Admin ခွင့်ပြုချက် မမှန်ကန်ပါ။' });
    }
    next();
  }

  // 1. Health & Catalog
  app.get('/api/v1/health', (req, res) => {
    res.json({
      ok: true,
      service: 'Athan Studio Backend',
      providers: getAvailablePaidProviders(),
      queue: queue.getMetrics(),
      stats: store.getStats(),
    });
  });

  app.get('/api/v1/catalog', (req, res) => {
    res.json({
      providers: getAvailablePaidProviders(),
      voices: PRESET_VOICES,
      moods: Object.entries(MOOD_STYLES).map(([id, m]) => ({
        id,
        labelMm: m.labelMm,
        labelEn: m.labelEn,
      })),
      pricing: {
        voiceCloneCreditCost: config.voiceCloneCreditCost,
        freeDailyChars: config.freeDailyChars,
        cacheHitCreditDiscount: config.cacheHitCreditDiscount,
      },
    });
  });

  // 2. Device Auth & Account Quota
  app.post('/api/v1/auth/session', (req, res) => {
    const { deviceId, displayName } = req.body || {};
    const user = store.registerOrLoginDevice({ deviceId, displayName });
    res.status(200).json({
      token: user.token,
      user: store.getPublicUserProfile(user),
      clonedVoices: store.listClonedVoices(user.id),
    });
  });

  app.get('/api/v1/account/me', requireAuth, (req, res) => {
    res.json({
      user: store.getPublicUserProfile(req.user),
      clonedVoices: store.listClonedVoices(req.user.id),
      queue: queue.getMetrics(),
    });
  });

  // 3. Myanmar KBZPay / WavePay Top-Up Code Redemption + Admin Generator
  app.post('/api/v1/account/redeem', requireAuth, (req, res) => {
    const { code } = req.body || {};
    const outcome = store.redeemTopupCode(req.user.id, code);
    if (!outcome.ok) {
      return res.status(400).json({ error: outcome.error });
    }
    res.json({
      ok: true,
      message: `အောင်မြင်ပါတယ်! Pro Credit ${outcome.code.credits.toLocaleString()} ထည့်သွင်းပြီးပါပြီ။`,
      user: store.getPublicUserProfile(outcome.user),
      redeemedCode: outcome.code.code,
    });
  });

  app.post('/api/v1/admin/topup-codes', requireAdmin, (req, res) => {
    const { credits = 20000, amountMmk = 10000, paymentMethod = 'KBZPay', count = 1 } = req.body || {};
    const n = Math.min(50, Math.max(1, Number(count)));
    const created = [];
    for (let i = 0; i < n; i++) {
      created.push(store.createTopupCode({ credits, amountMmk, paymentMethod }));
    }
    res.status(201).json({ codes: created });
  });

  app.get('/api/v1/admin/stats', requireAdmin, (req, res) => {
    res.json({
      stats: store.getStats(),
      queue: queue.getMetrics(),
      providers: getAvailablePaidProviders(),
    });
  });

  // 4. Paid/Managed TTS Synthesis with SHA-256 Cache + Priority Queue + Coalescing
  app.post('/api/v1/tts/synthesize', requireAuth, async (req, res) => {
    try {
      const {
        text,
        provider = config.defaultPaidProvider,
        voiceId = 'Puck',
        mood = 'STORY',
        speed = 1.0,
        mode = req.user.tier === 'pro' ? 'pro' : 'free',
        clonedVoiceId = null,
      } = req.body || {};

      const cleanText = String(text || '').trim();
      if (!cleanText) {
        return res.status(400).json({ error: 'အသံပြောင်းမည့် စာသား ထည့်ပေးပါ။' });
      }
      if (cleanText.length > 5000) {
        return res.status(400).json({ error: 'တစ်ကြိမ်လျှင် စာလုံး ၅,၀၀၀ ထက် မကျော်ရပါ။' });
      }

      let resolvedProvider = String(provider || config.defaultPaidProvider).toLowerCase();
      let resolvedVoiceId = String(voiceId || 'Puck');
      let clonedVoiceMeta = null;

      if (clonedVoiceId) {
        const cloned = store.getClonedVoice(clonedVoiceId);
        if (!cloned || cloned.userId !== req.user.id) {
          return res.status(404).json({ error: 'ရွေးချယ်ထားသော Cloned Voice ကို မတွေ့ပါ။' });
        }
        resolvedProvider = cloned.provider;
        resolvedVoiceId = cloned.externalVoiceId;
        const preferredFile = cloned.cleanedSampleFilename || cloned.sampleFilename;
        let candidatePath = preferredFile ? path.join(uploadsDir, preferredFile) : null;

        // Auto-clean & auto-transcribe legacy/mismatched local-f5 samples once so Burmese articulation stays 100% locked!
        if (cloned.provider === 'local-f5' && candidatePath && fs.existsSync(candidatePath) && !cloned.autoAlignedV5) {
          const alignedWavName = `${cloned.id}_aligned_v5.wav`;
          const alignedWavPath = path.join(uploadsDir, alignedWavName);
          try {
            await cleanVoiceSample({
              inputPath: candidatePath,
              outputWavPath: alignedWavPath,
              strength: 'studio',
              maxSeconds: 6.2,
            });
            const detected = await transcribeBurmeseReference(alignedWavPath);
            cloned.cleanedSampleFilename = alignedWavName;
            if (detected) {
              cloned.refText = detected;
              cloned.autoAlignedV5 = true;
            }
            store.saveClonedVoice(cloned);
            candidatePath = alignedWavPath;
          } catch {
            // Keep original sample if alignment helper fails
          }
        }

        clonedVoiceMeta = {
          id: cloned.id,
          name: cloned.name,
          refText: cloned.refText || '',
          samplePath: candidatePath && fs.existsSync(candidatePath) ? candidatePath : null,
        };
      }

      const effectiveMode = mode === 'pro' || clonedVoiceId ? 'pro' : 'free';
      const quotaCheck = store.checkTtsQuota(req.user, cleanText.length, effectiveMode);
      if (!quotaCheck.allowed) {
        return res.status(402).json({ error: quotaCheck.reason, quotaExceeded: true });
      }

      const cacheKey = computeAudioCacheKey({
        text: cleanText,
        provider: resolvedProvider,
        voiceId: clonedVoiceMeta ? `${resolvedVoiceId}:${clonedVoiceMeta.id}` : resolvedVoiceId,
        mood,
        speed,
      });

      // Instant SHA-256 Disk Cache Hit ($0 API cost, <20ms latency!)
      const cached = cache.get(cacheKey);
      if (cached) {
        const deduction = store.deductTtsQuota(req.user.id, cleanText.length, effectiveMode, true);
        const baseUrl = resolveBaseUrl(req);
        return res.status(200).json({
          status: 'completed',
          cacheHit: true,
          queuePosition: 0,
          estimatedWaitSec: 0,
          chargedCredits: deduction.chargedCredits,
          user: store.getPublicUserProfile(deduction.user),
          result: {
            audioId: cacheKey,
            audioUrl: `${baseUrl}/media/cache/${cached.audioFilename}`,
            srtUrl: `${baseUrl}/media/cache/${cached.srtFilename}`,
            mimeType: cached.mimeType,
            durationSec: cached.durationSec,
            provider: cached.provider,
            voiceId: cached.voiceId,
            mood: cached.mood,
            cacheHit: true,
          },
        });
      }

      // Enqueue into Priority Fast-Track Queue (Pro=1, Free=2) with Singleflight Coalescing
      const baseUrl = resolveBaseUrl(req);
      const priority = effectiveMode === 'pro' ? 1 : 2;
      const userId = req.user.id;

      const transientByokKey = String(req.headers['x-byok-provider-key'] || '').trim();
      const snapshot = queue.enqueue({
        userId,
        priority,
        coalesceKey: cacheKey,
        label: 'tts',
        executor: async () => {
          const synth = await routePaidSynthesis({
            provider: resolvedProvider,
            text: cleanText,
            voiceId: resolvedVoiceId,
            mood,
            clonedVoiceMeta,
            transientByokKey,
          });

          const tempMeta = cache.set(cacheKey, {
            audioBuffer: synth.audioBuffer,
            ext: synth.ext,
            mimeType: synth.mimeType,
            durationSec: 0,
            srtContent: '',
            provider: synth.provider,
            voiceId: resolvedVoiceId,
            mood,
          });

          const durationSec = await probeAudioDurationSec(tempMeta.audioPath);
          const srtContent = generateBurmeseSrt(cleanText, durationSec);

          const saved = cache.set(cacheKey, {
            audioBuffer: synth.audioBuffer,
            ext: synth.ext,
            mimeType: synth.mimeType,
            durationSec,
            srtContent,
            provider: synth.provider,
            voiceId: resolvedVoiceId,
            mood,
          });

          const deduction = store.deductTtsQuota(userId, cleanText.length, effectiveMode, false);

          return {
            audioId: cacheKey,
            audioUrl: `${baseUrl}/media/cache/${saved.audioFilename}`,
            srtUrl: `${baseUrl}/media/cache/${saved.srtFilename}`,
            mimeType: saved.mimeType,
            durationSec: saved.durationSec,
            provider: saved.provider,
            modelUsed: synth.modelUsed,
            voiceId: resolvedVoiceId,
            mood,
            cacheHit: false,
            chargedCredits: deduction.chargedCredits,
            user: store.getPublicUserProfile(deduction.user),
          };
        },
      });

      res.status(202).json(snapshot);
    } catch (err) {
      const code = err.statusCode || 500;
      res.status(code).json({ error: err.message || 'အသံထုတ်ရာတွင် အမှားဖြစ်ပွားပါသည်။' });
    }
  });

  app.get('/api/v1/jobs/:jobId', requireAuth, (req, res) => {
    const snap = queue.getJobSnapshot(req.params.jobId);
    if (!snap) {
      return res.status(404).json({ error: 'Job မတွေ့ပါ။' });
    }
    res.json({
      ...snap,
      user: store.getPublicUserProfile(req.user),
    });
  });

  // 5. Studio Voice Sample Noise-Reduction & Clarity Filter Preview
  app.post('/api/v1/voices/clean-sample', requireAuth, upload.single('sample'), async (req, res) => {
    try {
      if (!req.file || !req.file.buffer?.length) {
        return res.status(400).json({ error: 'အသံရှင်းရန် အသံဖိုင် အရင်တင်ပေးပါ။' });
      }
      const strength = String(req.body?.strength || 'studio').trim().toLowerCase();
      const tokenId = `clean_${crypto.randomBytes(6).toString('hex')}`;
      const origExt = path.extname(req.file.originalname || '.wav') || '.wav';
      const rawPath = path.join(uploadsDir, `${tokenId}_raw${origExt}`);
      const cleanWavPath = path.join(uploadsDir, `${tokenId}_clean.wav`);
      const previewMp3Name = `${tokenId}_preview.mp3`;
      const previewMp3Path = path.join(uploadsDir, previewMp3Name);

      fs.writeFileSync(rawPath, req.file.buffer);
      const info = await cleanVoiceSample({
        inputPath: rawPath,
        outputWavPath: cleanWavPath,
        outputPreviewMp3Path: previewMp3Path,
        strength,
        maxSeconds: 20,
      });
      const detectedRefText = await transcribeBurmeseReference(cleanWavPath);

      const baseUrl = resolveBaseUrl(req);
      res.status(200).json({
        ok: true,
        cleanedSampleId: `${tokenId}_clean.wav`,
        previewUrl: `${baseUrl}/media/uploads/${previewMp3Name}`,
        durationSec: info.durationSec,
        strength: info.strength,
        detectedRefText,
      });
    } catch (err) {
      res.status(500).json({ error: err.message || 'အသံရှင်းလင်းရေး Filter မအောင်မြင်ပါ။' });
    }
  });

  // 6. Paid Voice Cloning Endpoint (Fish Audio / ElevenLabs / Local M4 F5-Myanmar-TTS)
  app.get('/api/v1/voices/cloned', requireAuth, (req, res) => {
    res.json({ voices: store.listClonedVoices(req.user.id) });
  });

  app.post(
    '/api/v1/voices/clone',
    requireAuth,
    upload.fields([
      { name: 'sample', maxCount: 1 },
      { name: 'consent', maxCount: 1 },
    ]),
    async (req, res) => {
    try {
      const sampleFile = req.files?.sample?.[0] || req.file || null;
      const consentFile = req.files?.consent?.[0] || null;
      const name = String(req.body?.name || '').trim();
      const provider = String(req.body?.provider || '').trim().toLowerCase();
      const refText = String(req.body?.refText || '').trim();
      const applyFilter = String(req.body?.applyFilter ?? 'true') !== 'false';
      const filterStrength = String(req.body?.filterStrength || 'studio').trim().toLowerCase();
      const preCleanedId = String(req.body?.cleanedSampleId || '').trim();

      if (!name) {
        return res.status(400).json({ error: 'Voice အမည် ထည့်ပေးပါ။' });
      }

      const preCleanedPath =
        preCleanedId && !preCleanedId.includes('..') && !preCleanedId.includes('/')
          ? path.join(uploadsDir, preCleanedId)
          : null;
      const hasPreCleaned = Boolean(preCleanedPath && fs.existsSync(preCleanedPath));

      if (!hasPreCleaned && (!sampleFile || !sampleFile.buffer?.length)) {
        return res.status(400).json({ error: '၁၀–၃၀ စက္ကန့် အသံနမူနာဖိုင် တင်ပါ သို့မဟုတ် Mic ဖြင့် အသံဖမ်းပေးပါ။' });
      }

      const creditCheck = store.deductFeatureCredits(req.user.id, config.voiceCloneCreditCost);
      if (!creditCheck.ok) {
        return res.status(402).json({ error: creditCheck.reason, quotaExceeded: true });
      }

      const voiceId = `cv_${crypto.randomBytes(6).toString('hex')}`;
      let finalSampleFilename = '';
      let finalSampleBuffer = null;

      const maxSampleSec = provider === 'local-f5' ? 6.2 : 20;

      if (hasPreCleaned) {
        finalSampleFilename = `${voiceId}_clean.wav`;
        const destPath = path.join(uploadsDir, finalSampleFilename);
        if (provider === 'local-f5') {
          await cleanVoiceSample({
            inputPath: preCleanedPath,
            outputWavPath: destPath,
            strength: filterStrength,
            maxSeconds: 6.2,
          });
        } else {
          fs.copyFileSync(preCleanedPath, destPath);
        }
        finalSampleBuffer = fs.readFileSync(destPath);
      } else {
        const safeBase = path.basename(sampleFile.originalname || 'sample.wav').replace(/[^a-zA-Z0-9._-]/g, '_');
        const rawFilename = `${voiceId}_raw_${safeBase}`;
        const rawPath = path.join(uploadsDir, rawFilename);
        fs.writeFileSync(rawPath, sampleFile.buffer);

        if (applyFilter || provider === 'gemini') {
          finalSampleFilename = `${voiceId}_clean.wav`;
          const cleanPath = path.join(uploadsDir, finalSampleFilename);
          try {
            await cleanVoiceSample({
              inputPath: rawPath,
              outputWavPath: cleanPath,
              strength: filterStrength,
              maxSeconds: maxSampleSec,
            });
            finalSampleBuffer = fs.readFileSync(cleanPath);
          } catch {
            finalSampleFilename = rawFilename;
            finalSampleBuffer = sampleFile.buffer;
          }
        } else {
          finalSampleFilename = rawFilename;
          finalSampleBuffer = sampleFile.buffer;
        }
      }

      // Normalize optional Gemini 3.8 Consent Audio to 24kHz mono 16-bit PCM WAV
      let finalConsentBuffer = null;
      if (consentFile && consentFile.buffer?.length) {
        const consentExt = path.extname(consentFile.originalname || '.wav') || '.wav';
        const consentRawPath = path.join(uploadsDir, `${voiceId}_consent_raw${consentExt}`);
        const consentWavPath = path.join(uploadsDir, `${voiceId}_consent_clean.wav`);
        fs.writeFileSync(consentRawPath, consentFile.buffer);
        try {
          await cleanVoiceSample({
            inputPath: consentRawPath,
            outputWavPath: consentWavPath,
            strength: 'light',
            maxSeconds: 15,
          });
          finalConsentBuffer = fs.readFileSync(consentWavPath);
        } catch {
          finalConsentBuffer = consentFile.buffer;
        }
      }

      const finalSamplePath = path.join(uploadsDir, finalSampleFilename);
      // Always auto-transcribe the exact cleaned clip so ref_audio <-> ref_text align syllable-by-syllable!
      const autoRefText =
        provider === 'demo' || provider === 'gemini' ? '' : await transcribeBurmeseReference(finalSamplePath);
      const finalRefText = autoRefText || refText;

      const transientByokKey = String(req.headers['x-byok-provider-key'] || '').trim();
      const clonedResult = await createClonedVoiceOnProvider({
        provider,
        name,
        sampleBuffer: finalSampleBuffer,
        sampleFilename: finalSampleFilename,
        mimeType: finalSampleFilename.endsWith('.wav') ? 'audio/wav' : (sampleFile?.mimetype || 'audio/mpeg'),
        consentBuffer: finalConsentBuffer,
        consentMimeType: 'audio/wav',
        refText: finalRefText,
        transientByokKey,
      });

      const record = store.saveClonedVoice({
        id: voiceId,
        userId: req.user.id,
        name,
        provider: clonedResult.provider,
        externalVoiceId: clonedResult.externalVoiceId,
        status: clonedResult.status,
        language: 'my',
        refText: finalRefText,
        autoAlignedV5: Boolean(autoRefText),
        filterApplied: applyFilter,
        sampleFilename: finalSampleFilename,
        cleanedSampleFilename: finalSampleFilename,
        createdAt: new Date().toISOString(),
      });

      res.status(201).json({
        voice: record,
        user: store.getPublicUserProfile(store.getUserByToken(req.user.token)),
      });
    } catch (err) {
      const code = err.statusCode || 500;
      console.error('[Voice Clone Error]', {
        provider: req.body?.provider || 'default',
        status: code,
        message: err.message,
      });
      res.status(code).json({ error: err.message || 'Voice Clone လုပ်ရာတွင် အမှားဖြစ်ပွားပါသည်။' });
    }
  });

  app.delete('/api/v1/voices/cloned/:voiceId', requireAuth, (req, res) => {
    const ok = store.deleteClonedVoice(req.user.id, req.params.voiceId);
    if (!ok) return res.status(404).json({ error: 'Cloned Voice မတွေ့ပါ။' });
    res.json({ ok: true });
  });

  // Serve built Flutter Mobile Web App (PWA) on the same single origin so any phone can open & install it!
  const webDistDir = config.webDistDir;
  if (fs.existsSync(webDistDir)) {
    app.use(express.static(webDistDir));
    app.get(/^(?!\/api\/|\/media\/).*/, (req, res) => {
      res.sendFile(path.join(webDistDir, 'index.html'));
    });
  }

  return app;
}

// Start server when executed directly
const isMain = process.argv[1] && path.resolve(process.argv[1]) === path.resolve(fileURLToPath(import.meta.url));
if (isMain) {
  const app = createApp();
  app.listen(config.port, config.host, () => {
    console.log(`[Athan Studio Backend] Running at http://${config.host}:${config.port}`);
    console.log(`[Athan Studio Backend] Providers:`, getAvailablePaidProviders());
  });
}
