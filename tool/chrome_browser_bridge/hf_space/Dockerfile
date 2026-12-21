FROM node:22-bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    chromium \
    fonts-liberation \
    fonts-noto-color-emoji \
    ca-certificates \
  && rm -rf /var/lib/apt/lists/*

ENV HOST=0.0.0.0 \
    PORT=7860 \
    CDP_PORT=9222 \
    PROFILE_DIR=/data/chrome-profile

WORKDIR /app
COPY server.mjs ./

RUN mkdir -p /data/chrome-profile && chown -R node:node /app /data
USER node

EXPOSE 7860

CMD ["node", "server.mjs", "--chrome-path", "/usr/bin/chromium"]
