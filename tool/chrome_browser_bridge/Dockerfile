FROM node:22-bookworm-slim

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    ffmpeg \
    fonts-liberation \
    fonts-noto-color-emoji \
    gnupg \
    pulseaudio \
    pulseaudio-utils \
  && curl -fsSL https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o /tmp/chrome.deb \
  && apt-get install -y --no-install-recommends /tmp/chrome.deb \
  && rm -f /tmp/chrome.deb \
  && rm -rf /var/lib/apt/lists/*

ENV HOST=0.0.0.0 \
    PORT=9333 \
    CDP_PORT=9222 \
    PROFILE_DIR=/data/chrome-profile \
    PULSE_SERVER=unix:/tmp/pulse/native \
    PULSE_SINK=varian_sink

WORKDIR /app
COPY server.mjs start.sh ./
RUN chmod +x /app/start.sh

RUN mkdir -p /data/chrome-profile && chown -R node:node /app /data
USER node

EXPOSE 9333

ENTRYPOINT ["/app/start.sh"]
CMD ["node", "server.mjs", "--chrome-path", "/usr/bin/google-chrome"]
