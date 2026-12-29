FROM node:22-slim

# Install FFmpeg + Python3 + edge-tts + Nara Mini v1 ONNX runtime (Apache 2.0 Burmese TTS)
RUN apt-get update && apt-get install -y --no-install-recommends \
      ffmpeg \
      python3 \
      python3-venv \
      ca-certificates \
    && python3 -m venv /opt/venv-tts \
    && /opt/venv-tts/bin/pip install --no-cache-dir --upgrade pip \
       edge-tts huggingface_hub "numpy>=1.26,<3" "onnxruntime>=1.23.2" \
       "misaki==0.9.4" "phonemizer-fork==3.3.2" "espeakng-loader==0.2.4" \
    && /opt/venv-tts/bin/python -c "from huggingface_hub import snapshot_download; snapshot_download('YeeNyunn/nara-mini-v1', local_dir='/app/models/nara-mini-v1', allow_patterns=['LICENSE','NOTICE','config.json','inference_config.json','frontend/*','onnx/*'])" \
    && rm -rf /var/lib/apt/lists/* /root/.cache/huggingface

WORKDIR /app

# Install production Node.js backend dependencies
COPY backend/package.json backend/package-lock.json ./
RUN npm ci --omit=dev

# Copy backend source, Apache 2.0 Nara attribution notice, and pre-built Flutter Web PWA static bundle
COPY backend/src ./src
COPY backend/NOTICE_NARA_MINI_V1.txt ./NOTICE_NARA_MINI_V1.txt
COPY backend/.env.example ./.env.example
COPY backend/public-web ./public-web

RUN mkdir -p /data/cache /data/outputs /data/uploads

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=8799
ENV EDGE_TTS_PYTHON=/opt/venv-tts/bin/python
ENV NARA_TTS_PYTHON=/opt/venv-tts/bin/python
ENV NARA_MODEL_DIR=/app/models/nara-mini-v1
ENV NARA_MAX_CACHED_VOICES=1
ENV WEB_DIST_DIR=/app/public-web
ENV ATHAN_STORAGE_DIR=/data
ENV UNLIMITED_TESTING_MODE=false
ENV FREE_DAILY_CHARS=1000
ENV PRO_SIGNUP_BONUS_CREDITS=2500
ENV VOICE_CLONE_CREDIT_COST=500

EXPOSE 8799

HEALTHCHECK --interval=30s --timeout=5s --start-period=15s --retries=3 \
  CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||8799)+'/api/v1/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"

CMD ["node", "src/server.js"]
