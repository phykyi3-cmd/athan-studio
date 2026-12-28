import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { config, ensureStorageDirs } from './config.js';

function todayKey() {
  return new Date().toISOString().slice(0, 10);
}

function defaultState() {
  return {
    users: {},
    tokens: {},
    topupCodes: {
      'ATHAN-PRO-DEMO': {
        code: 'ATHAN-PRO-DEMO',
        credits: 20000,
        grantProTier: true,
        amountMmk: 10000,
        paymentMethod: 'KBZPay',
        createdAt: new Date().toISOString(),
        redeemedBy: null,
        redeemedAt: null,
      },
      'WAVE-CREATOR-50K': {
        code: 'WAVE-CREATOR-50K',
        credits: 50000,
        grantProTier: true,
        amountMmk: 22000,
        paymentMethod: 'WavePay',
        createdAt: new Date().toISOString(),
        redeemedBy: null,
        redeemedAt: null,
      },
    },
    clonedVoices: {},
    usageStats: {
      totalJobs: 0,
      cacheHits: 0,
      providerCalls: 0,
      charactersSynthesized: 0,
    },
  };
}

export class Store {
  constructor(dbPath = config.dbPath, { enforceQuota = !config.unlimitedTestingMode } = {}) {
    this.dbPath = dbPath;
    this.enforceQuota = enforceQuota;
    ensureStorageDirs();
    this.state = this._load();
  }

  _load() {
    try {
      if (fs.existsSync(this.dbPath)) {
        const parsed = JSON.parse(fs.readFileSync(this.dbPath, 'utf8'));
        return { ...defaultState(), ...parsed };
      }
    } catch {
      // Fall back to fresh state if file is unreadable
    }
    const fresh = defaultState();
    this._save(fresh);
    return fresh;
  }

  _save(nextState = this.state) {
    fs.mkdirSync(path.dirname(this.dbPath), { recursive: true });
    const tmpPath = `${this.dbPath}.${process.pid}.tmp`;
    fs.writeFileSync(tmpPath, JSON.stringify(nextState, null, 2), 'utf8');
    fs.renameSync(tmpPath, this.dbPath);
  }

  registerOrLoginDevice({ deviceId, displayName }) {
    const cleanDevice = String(deviceId || '').trim() || `dev_${crypto.randomBytes(6).toString('hex')}`;
    const existing = Object.values(this.state.users).find((u) => u.deviceId === cleanDevice);
    if (existing) {
      if (displayName && displayName.trim()) {
        existing.displayName = displayName.trim();
        this._save();
      }
      return this._normalizeUserQuota(existing);
    }

    const userId = `usr_${crypto.randomBytes(8).toString('hex')}`;
    const token = `ath_${crypto.randomBytes(24).toString('hex')}`;
    const user = {
      id: userId,
      deviceId: cleanDevice,
      token,
      displayName: (displayName || 'Myanmar Creator').trim(),
      tier: 'free',
      proCredits: config.proSignupBonusCredits,
      dailyFreeUsed: 0,
      dailyFreeDate: todayKey(),
      createdAt: new Date().toISOString(),
    };
    this.state.users[userId] = user;
    this.state.tokens[token] = userId;
    this._save();
    return user;
  }

  getUserByToken(token) {
    if (!token) return null;
    const userId = this.state.tokens[token];
    if (!userId) return null;
    const user = this.state.users[userId];
    if (!user) return null;
    return this._normalizeUserQuota(user);
  }

  _normalizeUserQuota(user) {
    const today = todayKey();
    if (user.dailyFreeDate !== today) {
      user.dailyFreeDate = today;
      user.dailyFreeUsed = 0;
      this._save();
    }
    return user;
  }

  checkTtsQuota(user, charCount, mode) {
    this._normalizeUserQuota(user);
    if (!this.enforceQuota) {
      return { allowed: true };
    }
    if (mode === 'pro') {
      if (user.proCredits < charCount) {
        return {
          allowed: false,
          reason: `Pro Credit မလုံလောက်ပါ (လိုအပ်ချက်: ${charCount}၊ လက်ကျန်: ${user.proCredits})။ KBZPay/WavePay Top-Up Code ဖြည့်သွင်းပါ။`,
        };
      }
      return { allowed: true };
    }

    const remaining = Math.max(0, config.freeDailyChars - user.dailyFreeUsed);
    if (charCount > remaining) {
      return {
        allowed: false,
        reason: `နေ့စဉ် Free Quota ပြည့်သွားပါပြီ (လက်ကျန်: ${remaining} စာလုံး)။ ကိုယ်ပိုင် API Key (BYOK) သုံးနိုင်သလို Pro Credit ဖြည့်ပြီး ဆက်သုံးနိုင်ပါတယ်။`,
      };
    }
    return { allowed: true };
  }

  deductTtsQuota(userId, charCount, mode, cacheHit) {
    const user = this.state.users[userId];
    if (!user) return null;
    this._normalizeUserQuota(user);

    const effectiveCharge = !this.enforceQuota
      ? 0
      : cacheHit
        ? Math.round(charCount * config.cacheHitCreditDiscount)
        : charCount;

    if (this.enforceQuota) {
      if (mode === 'pro') {
        user.proCredits = Math.max(0, user.proCredits - effectiveCharge);
      } else {
        user.dailyFreeUsed += effectiveCharge;
      }
    }

    this.state.usageStats.totalJobs += 1;
    if (cacheHit) {
      this.state.usageStats.cacheHits += 1;
    } else {
      this.state.usageStats.providerCalls += 1;
    }
    this.state.usageStats.charactersSynthesized += charCount;
    this._save();
    return { user, chargedCredits: effectiveCharge };
  }

  deductFeatureCredits(userId, cost, statKey = null) {
    const user = this.state.users[userId];
    if (!user) return { ok: false, reason: 'User not found' };
    if (!this.enforceQuota) {
      if (statKey && typeof this.state.usageStats[statKey] === 'number') {
        this.state.usageStats[statKey] += 1;
        this._save();
      }
      return { ok: true, remainingCredits: user.proCredits };
    }
    if (user.tier !== 'pro' && user.proCredits < cost) {
      return { ok: false, reason: 'Pro Version သို့မဟုတ် Pro Credit လိုအပ်ပါသည်။' };
    }
    if (user.proCredits < cost) {
      return {
        ok: false,
        reason: `Pro Credit မလုံလောက်ပါ (လိုအပ်ချက်: ${cost}၊ လက်ကျန်: ${user.proCredits})။`,
      };
    }
    user.proCredits -= cost;
    if (statKey && typeof this.state.usageStats[statKey] === 'number') {
      this.state.usageStats[statKey] += 1;
    }
    this._save();
    return { ok: true, remainingCredits: user.proCredits };
  }

  createTopupCode({ credits, amountMmk = 10000, paymentMethod = 'KBZPay', prefix = 'ATH' }) {
    const rand = crypto.randomBytes(3).toString('hex').toUpperCase();
    const code = `${prefix}-${rand}-${Math.round(credits / 1000)}K`;
    const record = {
      code,
      credits: Number(credits),
      grantProTier: true,
      amountMmk: Number(amountMmk),
      paymentMethod,
      createdAt: new Date().toISOString(),
      redeemedBy: null,
      redeemedAt: null,
    };
    this.state.topupCodes[code] = record;
    this._save();
    return record;
  }

  redeemTopupCode(userId, rawCode) {
    const code = String(rawCode || '').trim().toUpperCase();
    const entry = this.state.topupCodes[code];
    if (!entry) {
      return { ok: false, error: 'Top-Up Code မှားယွင်းနေပါသည်။ ပြန်စစ်ပေးပါ။' };
    }
    if (entry.redeemedBy) {
      return { ok: false, error: 'ဒီ Top-Up Code ကို အသုံးပြုပြီးသား ဖြစ်နေပါတယ်။' };
    }
    const user = this.state.users[userId];
    if (!user) {
      return { ok: false, error: 'အကောင့် မတွေ့ပါ။' };
    }
    user.proCredits += entry.credits;
    if (entry.grantProTier) {
      user.tier = 'pro';
    }
    entry.redeemedBy = userId;
    entry.redeemedAt = new Date().toISOString();
    this._save();
    return { ok: true, user, code: entry };
  }

  saveClonedVoice(voice) {
    this.state.clonedVoices[voice.id] = voice;
    this._save();
    return voice;
  }

  listClonedVoices(userId) {
    return Object.values(this.state.clonedVoices)
      .filter((v) => v.userId === userId)
      .sort((a, b) => (a.createdAt < b.createdAt ? 1 : -1));
  }

  getClonedVoice(voiceId) {
    return this.state.clonedVoices[voiceId] || null;
  }

  deleteClonedVoice(userId, voiceId) {
    const existing = this.state.clonedVoices[voiceId];
    if (!existing || existing.userId !== userId) return false;
    delete this.state.clonedVoices[voiceId];
    this._save();
    return true;
  }

  getPublicUserProfile(user) {
    this._normalizeUserQuota(user);
    return {
      id: user.id,
      displayName: user.displayName,
      tier: this.enforceQuota ? user.tier : 'pro',
      proCredits: this.enforceQuota ? user.proCredits : 999999,
      dailyFreeUsed: this.enforceQuota ? user.dailyFreeUsed : 0,
      dailyFreeLimit: config.freeDailyChars,
      dailyFreeRemaining: this.enforceQuota
        ? Math.max(0, config.freeDailyChars - user.dailyFreeUsed)
        : config.freeDailyChars,
      unlimitedTestingMode: !this.enforceQuota,
    };
  }

  getStats() {
    const { totalJobs, cacheHits, providerCalls, charactersSynthesized } = this.state.usageStats;
    return {
      totalUsers: Object.keys(this.state.users).length,
      totalClonedVoices: Object.keys(this.state.clonedVoices).length,
      totalJobs,
      cacheHits,
      providerCalls,
      cacheHitRate: totalJobs > 0 ? Number(((cacheHits / totalJobs) * 100).toFixed(1)) : 0,
      charactersSynthesized,
    };
  }
}
