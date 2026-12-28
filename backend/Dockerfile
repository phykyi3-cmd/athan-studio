FROM node:22-alpine

RUN apk add --no-cache ffmpeg

WORKDIR /app
COPY package.json package-lock.json* ./
RUN npm ci --omit=dev || npm install --omit=dev

COPY src ./src
COPY .env.example ./.env.example

RUN mkdir -p /app/storage/cache /app/storage/outputs /app/storage/uploads

EXPOSE 8799
ENV PORT=8799
CMD ["node", "src/server.js"]
