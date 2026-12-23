(() => {
  const params = new URLSearchParams(window.location.search);
  const sessionId = params.get('session') || '';
  const channelName = sessionId ? `varian-projector-${sessionId}` : '';

  const statusCard = document.getElementById('status-card');
  const statusTitle = document.getElementById('status-title');
  const statusSubtitle = document.getElementById('status-subtitle');
  const stage = document.getElementById('stage');
  const slideImg = document.getElementById('slide-img');
  const overlayCanvas = document.getElementById('overlay-canvas');
  const fullscreenBtn = document.getElementById('fullscreen-btn');
  const ctx = overlayCanvas ? overlayCanvas.getContext('2d') : null;

  let slideWidth = 960;
  let slideHeight = 540;
  let latestOverlay = null;
  let animFrameId = 0;

  function showStatus(title, subtitle) {
    if (stage) stage.style.display = 'none';
    if (statusCard) statusCard.style.display = 'block';
    if (statusTitle) statusTitle.textContent = title;
    if (statusSubtitle) statusSubtitle.textContent = subtitle;
  }

  function resizeStage() {
    if (!stage || stage.style.display === 'none') return;
    const availW = Math.max(120, window.innerWidth - 32);
    const availH = Math.max(120, window.innerHeight - 32);
    const ratio = slideWidth / Math.max(1, slideHeight);
    let targetW = availW;
    let targetH = targetW / ratio;
    if (targetH > availH) {
      targetH = availH;
      targetW = targetH * ratio;
    }
    stage.style.width = `${Math.round(targetW)}px`;
    stage.style.height = `${Math.round(targetH)}px`;
    if (overlayCanvas) {
      const dpr = window.devicePixelRatio || 1;
      overlayCanvas.width = Math.max(1, Math.round(targetW * dpr));
      overlayCanvas.height = Math.max(1, Math.round(targetH * dpr));
    }
    drawOverlay();
  }

  function drawOverlay() {
    if (!ctx || !overlayCanvas) return;
    const w = overlayCanvas.width;
    const h = overlayCanvas.height;
    ctx.clearRect(0, 0, w, h);
    if (!latestOverlay) return;

    const dpr = window.devicePixelRatio || 1;
    const minDim = Math.min(w, h);

    // 1. Ink strokes
    const strokes = Array.isArray(latestOverlay.strokes) ? latestOverlay.strokes : [];
    for (const s of strokes) {
      const pts = Array.isArray(s.points) ? s.points : [];
      if (pts.length === 0) continue;
      ctx.save();
      ctx.strokeStyle = s.color || '#ef4444';
      ctx.globalAlpha = s.highlighter ? 0.36 : 1.0;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      const baseWidth = (Number(s.width) || 4) * (minDim / 540);
      ctx.lineWidth = s.highlighter ? baseWidth * 3.4 : baseWidth;
      ctx.beginPath();
      ctx.moveTo(pts[0].x * w, pts[0].y * h);
      for (let i = 1; i < pts.length; i++) {
        ctx.lineTo(pts[i].x * w, pts[i].y * h);
      }
      if (pts.length === 1) {
        ctx.lineTo(pts[0].x * w + 0.1, pts[0].y * h + 0.1);
      }
      ctx.stroke();
      ctx.restore();
    }

    // 2. Spotlight
    if (latestOverlay.spotlight && typeof latestOverlay.spotlight.x === 'number') {
      const cx = latestOverlay.spotlight.x * w;
      const cy = latestOverlay.spotlight.y * h;
      const r = Math.max(52 * dpr, minDim * 0.17);
      ctx.save();
      ctx.fillStyle = 'rgba(0, 0, 0, 0.64)';
      ctx.fillRect(0, 0, w, h);
      ctx.globalCompositeOperation = 'destination-out';
      const grad = ctx.createRadialGradient(cx, cy, r * 0.1, cx, cy, r * 1.18);
      grad.addColorStop(0, 'rgba(0,0,0,1)');
      grad.addColorStop(0.72, 'rgba(0,0,0,0.92)');
      grad.addColorStop(1, 'rgba(0,0,0,0)');
      ctx.fillStyle = grad;
      ctx.beginPath();
      ctx.arc(cx, cy, r * 1.18, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    // 3. Laser comet trail & dot
    const now = Date.now();
    const trail = Array.isArray(latestOverlay.trail) ? latestOverlay.trail : [];
    const laserColor = latestOverlay.laserColor || '#ef4444';
    let hasActiveTrail = false;
    if (trail.length >= 2) {
      for (let i = 1; i < trail.length; i++) {
        const age = now - Number(trail[i].t || 0);
        const life = Math.max(0, Math.min(1, 1 - age / 650));
        if (life <= 0) continue;
        hasActiveTrail = true;
        ctx.save();
        ctx.strokeStyle = laserColor;
        ctx.globalAlpha = 0.85 * life;
        ctx.lineCap = 'round';
        ctx.lineWidth = (3.6 * life + 1) * dpr;
        ctx.beginPath();
        ctx.moveTo(trail[i - 1].x * w, trail[i - 1].y * h);
        ctx.lineTo(trail[i].x * w, trail[i].y * h);
        ctx.stroke();
        ctx.restore();
      }
    }

    if (latestOverlay.laser && typeof latestOverlay.laser.x === 'number') {
      const lx = latestOverlay.laser.x * w;
      const ly = latestOverlay.laser.y * h;
      ctx.save();
      ctx.fillStyle = laserColor;
      ctx.globalAlpha = 0.28;
      ctx.beginPath();
      ctx.arc(lx, ly, 14 * dpr, 0, Math.PI * 2);
      ctx.fill();
      ctx.globalAlpha = 1;
      ctx.beginPath();
      ctx.arc(lx, ly, 6 * dpr, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#ffffff';
      ctx.beginPath();
      ctx.arc(lx, ly, 2.5 * dpr, 0, Math.PI * 2);
      ctx.fill();
      ctx.restore();
    }

    if (hasActiveTrail) {
      cancelAnimationFrame(animFrameId);
      animFrameId = requestAnimationFrame(drawOverlay);
    }
  }

  if (fullscreenBtn) {
    fullscreenBtn.addEventListener('click', () => {
      if (document.fullscreenElement) {
        document.exitFullscreen().catch(() => {});
      } else if (document.documentElement.requestFullscreen) {
        document.documentElement.requestFullscreen().catch(() => {});
      }
    });
  }

  window.addEventListener('resize', resizeStage);

  if (!channelName || typeof BroadcastChannel === 'undefined') {
    showStatus('Projector unavailable', 'Open this window from Varian Present Mode.');
    return;
  }

  const channel = new BroadcastChannel(channelName);
  channel.addEventListener('message', (event) => {
    const msg = event.data;
    if (!msg || typeof msg !== 'object') return;
    if (msg.type === 'slide') {
      if (msg.blackout) {
        showStatus('Presentation paused', 'Waiting for presenter to resume.');
        return;
      }
      slideWidth = Number(msg.width) || 960;
      slideHeight = Number(msg.height) || 540;
      if (typeof msg.title === 'string' && msg.title.trim()) {
        document.title = `${msg.title} - Audience Projector`;
      }
      if (slideImg && typeof msg.imageDataUrl === 'string') {
        slideImg.src = msg.imageDataUrl;
      }
      if (statusCard) statusCard.style.display = 'none';
      if (stage) stage.style.display = 'block';
      resizeStage();
    } else if (msg.type === 'overlay') {
      latestOverlay = msg;
      drawOverlay();
    } else if (msg.type === 'close') {
      showStatus('Presentation ended', 'You can close this audience window.');
      window.close();
    }
  });

  channel.postMessage({ type: 'ready' });
})();
