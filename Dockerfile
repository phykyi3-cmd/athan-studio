FROM node:22-slim

# Install FFmpeg + Python3 edge-tts for Free Burmese Neural TTS & Studio Noise Reduction Filter
RUN apt-get update && apt-get install -y --no-install-recommends \
      ffmpeg \
      python3 \
      python3-venv \
      ca-certificates \
    && python3 -m venv /opt/venv-tts \
    && /opt/venv-tts/bin/pip install --no-cache-dir --upgrade pip edge-tts \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install production Node.js backend dependencies
COPY backend/package.json backend/package-lock.json ./
RUN npm ci --omit=dev

# Copy backend source and pre-built Flutter Web PWA static bundle
COPY backend/src ./src
COPY backend/.env.example ./.env.example
COPY backend/public-web ./public-web

RUN mkdir -p /data/cache /data/outputs /data/uploads

ENV NODE_ENV=production
ENV HOST=0.0.0.0
ENV PORT=8799
ENV EDGE_TTS_PYTHON=/opt/venv-tts/bin/python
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
