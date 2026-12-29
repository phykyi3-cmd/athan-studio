# Athan Studio (အသံ Studio) — Commercial Myanmar TTS & Voice Cloning App

Full-stack commercial Myanmar Text-to-Speech (TTS) & Voice Cloning platform featuring a **Flutter Mobile + Web PWA** client and a **Node.js Fast-Track Priority Queue & SHA-256 Deduplication Cache** backend.

[![Deploy to Render](https://render.com/images/deploy-to-render-button.svg)](https://render.com/deploy?repo=https://github.com/phykyi3-cmd/athan-studio)

## Core Features
- **OpenRouter All-in-One TTS & Voice Cloning (1 Key = 56+ Models)**
  - Supports `OPENROUTER_API_KEY` on Backend (Pro Cloud) and on-device (Free BYOK) via `POST https://openrouter.ai/api/v1/audio/speech` — unlocking **Google Gemini 3.8 Flash TTS**, **ElevenLabs v4**, and **Fish Audio S3 Pro (`:free` fallback + stateless `input_references` Voice Cloning)**.
- **Free BYOK + Daily Burmese Neural TTS (Neon Green `#CFFF04`)**
  - Users can plug in their own Gemini / Fish Audio / ElevenLabs API keys (stored strictly on-device in Android Keystore / Web Storage) OR use the server's free daily Burmese Neural TTS quota (1,000 chars/day).
- **Pro Cloud Fast-Track & Voice Cloning (Neon Orange `#FF5C00`)**
  - In-App Mic Recording + File Upload + Studio FFmpeg Noise-Reduction Filter (`Light` / `Studio` / `Strong`).
  - **Fish Audio** Hosted Model + automatic **Zero-Shot Inline Reference Cloning** (MessagePack + `s3-pro` → `s3-pro-free` → `s2.1-pro-free` fallback).
  - **ElevenLabs v3** Ultra-HD Multilingual Voice Cloning.
  - Priority Fast-Track Queue (`pro=1`, `free=2`), Singleflight deduplication, SHA-256 disk audio cache (`0` credit cost on cache hits), and KBZPay/WavePay Top-Up Code redemption.
- **Commercial Quota Protection**
  - `UNLIMITED_TESTING_MODE=false` by default in production (`FREE_DAILY_CHARS=1000`, `PRO_SIGNUP_BONUS_CREDITS=2500`, `VOICE_CLONE_CREDIT_COST=500`).

## 1-Click 24/7 Cloud Hosting (Web PWA + Backend)
1. Click **Deploy to Render** above (uses `Dockerfile` + `render.yaml` with FFmpeg + Python `edge-tts` + pre-built Flutter Web PWA).
2. *(Optional)* In Render Environment Variables, add your own server-side **`OPENROUTER_API_KEY`** (recommended — 1 key powers Gemini 3.8, ElevenLabs v4, and Fish Audio S3 Pro + Voice Cloning) or direct `GEMINI_API_KEY`, `FISH_AUDIO_API_KEY`, `ELEVENLABS_API_KEY` for Pro Cloud users.
3. Share your permanent HTTPS URL (`https://athan-studio.onrender.com`) — works on Android & iPhone with Mic Recording and "Add to Home Screen" PWA install!

### Alternative: Fly.io (`fly.toml`)
```bash
fly launch --copy-config --no-deploy
fly volumes create athan_data --region sin --size 1
fly deploy
```

## Android Release `.apk` (Automated via GitHub Actions)
- Every push to `main` (or manual run of **Actions → Build Athan Studio Android APK & Verify**) automatically compiles `athan-studio-android.apk` and publishes it under **GitHub Releases (`latest-apk`)**.
- To point the `.apk` to your deployed 24/7 server URL, run the workflow manually and enter your Cloud HTTPS URL in `backend_url` (or set repository variable `ATHAN_BACKEND_URL`).
