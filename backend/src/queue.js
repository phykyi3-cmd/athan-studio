import crypto from 'node:crypto';
import { config } from './config.js';

/**
 * Priority Fast-Track Job Queue with In-Flight Request Coalescing (Singleflight).
 * - Pro users get priority 1 (fast lane); Free users get priority 2.
 * - Identical concurrent synthesis requests coalesce into one upstream API call!
 * - Caps upstream concurrency so Paid API Keys never hit burst rate-limit bans.
 */
export class PriorityJobQueue {
  constructor({
    maxConcurrent = config.maxConcurrentJobs,
    maxQueueLength = config.queueMaxLength,
  } = {}) {
    this.maxConcurrent = maxConcurrent;
    this.maxQueueLength = maxQueueLength;
    this.activeCount = 0;
    this.waiting = [];
    this.jobs = new Map();
    this.inFlightByKey = new Map();
    this.recentDurationsMs = [1800];
  }

  get avgDurationSec() {
    const sum = this.recentDurationsMs.reduce((a, b) => a + b, 0);
    return Math.max(1, Math.round(sum / this.recentDurationsMs.length / 1000));
  }

  enqueue({ userId, priority = 2, coalesceKey = null, label = 'tts', executor }) {
    if (this.waiting.length >= this.maxQueueLength) {
      const err = new Error('လက်ရှိ တန်းစီနေသူ အရမ်းများနေပါတယ်။ စက္ကန့်အနည်းငယ် စောင့်ပြီး ပြန်ကြိုးစားပေးပါ။');
      err.statusCode = 429;
      throw err;
    }

    const jobId = `job_${crypto.randomBytes(6).toString('hex')}`;
    const job = {
      id: jobId,
      userId,
      label,
      priority,
      coalesceKey,
      status: 'queued',
      createdAt: Date.now(),
      startedAt: null,
      completedAt: null,
      result: null,
      error: null,
      coalesced: false,
    };
    this.jobs.set(jobId, job);

    // Coalesce duplicate in-flight requests so the owner only pays ONCE
    if (coalesceKey && this.inFlightByKey.has(coalesceKey)) {
      job.coalesced = true;
      job.status = 'processing';
      job.startedAt = Date.now();
      const sharedPromise = this.inFlightByKey.get(coalesceKey);
      sharedPromise
        .then((res) => {
          job.status = 'completed';
          job.completedAt = Date.now();
          job.result = { ...res, cacheHit: true, coalesced: true };
        })
        .catch((err) => {
          job.status = 'failed';
          job.completedAt = Date.now();
          job.error = err.message || String(err);
        });
      return this.getJobSnapshot(jobId);
    }

    let resolveShared;
    let rejectShared;
    const sharedPromise = new Promise((resolve, reject) => {
      resolveShared = resolve;
      rejectShared = reject;
    });
    // Prevent unhandled rejection when caller polls status instead of awaiting
    sharedPromise.catch(() => {});

    if (coalesceKey) {
      this.inFlightByKey.set(coalesceKey, sharedPromise);
    }

    const item = { job, executor, resolveShared, rejectShared };
    this._insertByPriority(item);
    this._drain();
    this._pruneOldJobs();

    return this.getJobSnapshot(jobId);
  }

  _insertByPriority(item) {
    const idx = this.waiting.findIndex((w) => w.job.priority > item.job.priority);
    if (idx === -1) {
      this.waiting.push(item);
    } else {
      this.waiting.splice(idx, 0, item);
    }
  }

  _drain() {
    while (this.activeCount < this.maxConcurrent && this.waiting.length > 0) {
      const next = this.waiting.shift();
      this.activeCount += 1;
      const { job, executor, resolveShared, rejectShared } = next;
      job.status = 'processing';
      job.startedAt = Date.now();

      Promise.resolve()
        .then(() => executor(job))
        .then((res) => {
          job.status = 'completed';
          job.completedAt = Date.now();
          job.result = res;
          const elapsed = job.completedAt - job.startedAt;
          this.recentDurationsMs.push(elapsed);
          if (this.recentDurationsMs.length > 20) this.recentDurationsMs.shift();
          resolveShared(res);
        })
        .catch((err) => {
          job.status = 'failed';
          job.completedAt = Date.now();
          job.error = err?.message || String(err);
          rejectShared(err);
        })
        .finally(() => {
          this.activeCount -= 1;
          if (job.coalesceKey) {
            this.inFlightByKey.delete(job.coalesceKey);
          }
          this._drain();
        });
    }
  }

  getJobSnapshot(jobId) {
    const job = this.jobs.get(jobId);
    if (!job) return null;
    const queueIndex = this.waiting.findIndex((w) => w.job.id === jobId);
    const position = queueIndex === -1 ? 0 : queueIndex + 1;
    const estimatedWaitSec =
      job.status === 'queued'
        ? Math.max(1, Math.ceil((position / this.maxConcurrent) * this.avgDurationSec))
        : job.status === 'processing'
          ? Math.max(1, Math.ceil(this.avgDurationSec / 2))
          : 0;

    return {
      jobId: job.id,
      status: job.status,
      label: job.label,
      priority: job.priority === 1 ? 'fast_track' : 'standard',
      queuePosition: position,
      estimatedWaitSec,
      coalesced: job.coalesced,
      result: job.result,
      error: job.error,
      createdAt: job.createdAt,
      completedAt: job.completedAt,
    };
  }

  getMetrics() {
    return {
      activeWorkers: this.activeCount,
      maxWorkers: this.maxConcurrent,
      queuedJobs: this.waiting.length,
      avgProcessingSec: this.avgDurationSec,
    };
  }

  _pruneOldJobs() {
    if (this.jobs.size <= 300) return;
    const cutoff = Date.now() - 30 * 60 * 1000;
    for (const [id, j] of this.jobs.entries()) {
      if ((j.status === 'completed' || j.status === 'failed') && j.completedAt < cutoff) {
        this.jobs.delete(id);
      }
    }
  }
}
