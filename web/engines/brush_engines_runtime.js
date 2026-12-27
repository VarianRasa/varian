// Unified lazy-loaded browser bridge exposing all 4 native-language brush
// engines to Flutter Web (`dart:js_interop`).
//
// - Hokusai / libmypaint: Rust -> raw WebAssembly (`hokusai_bridge.wasm`)
// - Saier:                Rust -> raw WebAssembly (`saier_wasm.wasm`)
// - CapyCanvas:           Rust -> raw WebAssembly (`capycanvas_bridge.wasm`)
// - p5.brush v3.3.2:      Standalone JS / WebGL2 (`brush.esm.js`)

const status = {
  hokusai: 'idle',
  saier: 'idle',
  capycanvas: 'idle',
  p5brush: 'idle',
};

let hokusaiMod = null;
let saierMod = null;
let capyMod = null;
let p5Mod = null;

async function ensureHokusai() {
  if (hokusaiMod) return hokusaiMod;
  status.hokusai = 'loading';
  try {
    hokusaiMod = await import('./hokusai/hokusai_loader.js');
    await hokusaiMod.loadHokusai();
    status.hokusai = 'ready';
    return hokusaiMod;
  } catch (err) {
    status.hokusai = 'unavailable';
    console.warn('Hokusai WASM engine unavailable:', err);
    return null;
  }
}

async function ensureSaier() {
  if (saierMod) return saierMod;
  status.saier = 'loading';
  try {
    saierMod = await import('./saier/saier_loader.js');
    await saierMod.loadSaier();
    status.saier = 'ready';
    return saierMod;
  } catch (err) {
    status.saier = 'unavailable';
    console.warn('Saier WASM engine unavailable:', err);
    return null;
  }
}

async function ensureCapyCanvas() {
  if (capyMod) return capyMod;
  status.capycanvas = 'loading';
  try {
    capyMod = await import('./capycanvas/capycanvas_loader.js');
    await capyMod.loadCapyCanvas();
    status.capycanvas = 'ready';
    return capyMod;
  } catch (err) {
    status.capycanvas = 'unavailable';
    console.warn('CapyCanvas WASM engine unavailable:', err);
    return null;
  }
}

async function ensureP5Brush() {
  if (p5Mod) return p5Mod;
  status.p5brush = 'loading';
  try {
    p5Mod = await import('./p5brush/p5brush_bridge.js');
    status.p5brush = p5Mod.isAvailable() ? 'ready' : 'unavailable';
    return p5Mod.isAvailable() ? p5Mod : null;
  } catch (err) {
    status.p5brush = 'unavailable';
    console.warn('p5.brush JS WebGL2 engine unavailable:', err);
    return null;
  }
}

window.varianBrushEngines = {
  getStatus(engine) {
    return status[engine] || 'idle';
  },
  async warmup(engine) {
    switch (engine) {
      case 'hokusai':
      case 'libmypaint':
        return Boolean(await ensureHokusai());
      case 'saier':
        return Boolean(await ensureSaier());
      case 'capycanvas':
        return Boolean(await ensureCapyCanvas());
      case 'p5brush':
        return Boolean(await ensureP5Brush());
      default:
        return false;
    }
  },
  async renderHokusaiStroke(payload) {
    const mod = await ensureHokusai();
    if (!mod) return null;
    return mod.renderMybStrokeRgba(payload);
  },
  async rasterizeSaierDab(params, rgba, tipBmp, paperBmp) {
    const mod = await ensureSaier();
    if (!mod) return null;
    return mod.rasterizeDabRgba(params, rgba, tipBmp, paperBmp);
  },
  async sampleSaierRegion(params, rgba, tipBmp, paperBmp) {
    const mod = await ensureSaier();
    if (!mod) return null;
    return mod.sampleRegionRgba(params, rgba, tipBmp, paperBmp);
  },
  async renderCapyCanvasStroke(payload) {
    const mod = await ensureCapyCanvas();
    if (!mod) return null;
    return mod.renderPresetStrokeRgba(payload);
  },
  async renderP5Stroke(configJson) {
    const mod = await ensureP5Brush();
    if (!mod) return null;
    return mod.renderStrokeRgba(configJson);
  },
  async listP5Brushes() {
    const mod = await ensureP5Brush();
    return mod ? mod.listBrushes() : [];
  },
  async listP5Fields() {
    const mod = await ensureP5Brush();
    return mod ? mod.listFields() : [];
  },
};
