// Real standalone p5.brush v3.3.2 bridge for Varian Flutter Web.
// Executes the unmodified upstream `p5.brush/dist/brush.esm.js` engine
// on an offscreen WebGL2 canvas and returns straight RGBA8 pixels.
//
// Copyright / license of upstream bundle: MIT (see LICENSE.md).

import * as brush from './brush.esm.js';

let _canvas = null;
let _width = 0;
let _height = 0;

function ensureTarget(width, height) {
  const w = Math.max(1, Math.round(width));
  const h = Math.max(1, Math.round(height));
  if (_canvas && _width === w && _height === h) return _canvas;
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  brush.load(canvas);
  brush.angleMode(brush.DEGREES);
  _canvas = canvas;
  _width = w;
  _height = h;
  return canvas;
}

function colorFromHexOrRgba(input) {
  if (typeof input === 'string' && input.trim()) return input.trim();
  return '#111827';
}

function normalizePoints(points) {
  if (!Array.isArray(points)) return [];
  const out = [];
  for (let i = 0; i < points.length; i++) {
    const p = points[i];
    if (!Array.isArray(p) || p.length < 2) continue;
    const x = Number(p[0]);
    const y = Number(p[1]);
    const pressure = p.length >= 3 ? Number(p[2]) : 1.0;
    if (!Number.isFinite(x) || !Number.isFinite(y)) continue;
    out.push([x, y, Number.isFinite(pressure) ? Math.max(0.05, Math.min(1.0, pressure)) : 1.0]);
  }
  return out;
}

function registerCustomBrush(cfg) {
  if (!cfg || !cfg.customBrushName || !cfg.customBrushSpec) return cfg?.brushName || 'HB';
  try {
    brush.add(cfg.customBrushName, cfg.customBrushSpec);
    return cfg.customBrushName;
  } catch (err) {
    console.warn('p5.brush add failed:', err);
    return cfg.brushName || 'HB';
  }
}

export function isAvailable() {
  try {
    const probe = document.createElement('canvas');
    return Boolean(probe.getContext('webgl2'));
  } catch (_) {
    return false;
  }
}

export function listBrushes() {
  try {
    return brush.box();
  } catch (_) {
    return [];
  }
}

export function listFields() {
  try {
    return brush.listFields();
  } catch (_) {
    return [];
  }
}

export function renderStrokeRgba(configJson) {
  const cfg = typeof configJson === 'string' ? JSON.parse(configJson) : configJson;
  const width = Math.max(1, Math.round(Number(cfg.width) || 128));
  const height = Math.max(1, Math.round(Number(cfg.height) || 128));
  const canvas = ensureTarget(width, height);
  const points = normalizePoints(cfg.points);
  if (points.length === 0) return new Uint8Array(width * height * 4);

  const color = colorFromHexOrRgba(cfg.color);
  const weight = Math.max(0.25, Number(cfg.weight) || 1.0);
  const seed = Number.isFinite(Number(cfg.seed)) ? Number(cfg.seed) : 42;
  const brushName = registerCustomBrush(cfg);

  brush.clear();
  brush.seed(seed);
  brush.noiseSeed(seed);
  brush.push();
  brush.translate(-width / 2, -height / 2);

  if (Number.isFinite(Number(cfg.brushScale)) && Number(cfg.brushScale) > 0) {
    brush.scaleBrushes(Number(cfg.brushScale));
  }

  // Vector flow field / wiggle
  brush.noField();
  if (cfg.fieldType && cfg.fieldType !== 'none') {
    if (cfg.fieldType === 'wiggle') {
      brush.wiggle(Number(cfg.fieldStrength) || 3);
    } else {
      try {
        brush.field(cfg.fieldType);
      } catch (_) {
        brush.noField();
      }
    }
    if (Number.isFinite(Number(cfg.fieldTime))) {
      try {
        brush.refreshField(Number(cfg.fieldTime));
      } catch (_) {
        // Optional animation tick
      }
    }
  }

  // Fill / wash
  brush.noFill();
  brush.noWash();
  if (cfg.fillEnabled && points.length >= 3) {
    if (cfg.washOnly) {
      brush.wash(color, Math.round(Number(cfg.opacity) || 150));
    } else {
      brush.fill(color, Math.round(Number(cfg.opacity) || 150));
      brush.fillBleed(
        Number(cfg.fillBleedStrength) || 0.25,
        cfg.fillBleedDirection === 'in' ? 'in' : 'out'
      );
      brush.fillTexture(
        Number(cfg.fillTexture) || 0.4,
        Number(cfg.fillBorder) || 0.35
      );
    }
  }

  // Hatch / cross-hatch
  brush.noHatch();
  if (cfg.hatchEnabled && points.length >= 3) {
    brush.hatchStyle(brushName, color, weight);
    brush.hatch(
      Math.max(2, Number(cfg.hatchDistance) || 6),
      Number(cfg.hatchAngle) || 45,
      {
        rand: Number(cfg.hatchRand) || 0,
        continuous: Boolean(cfg.hatchContinuous),
        gradient: Number(cfg.hatchGradient) || 0,
      }
    );
  }

  // Mass fill
  brush.noMass();
  if (cfg.massEnabled && points.length >= 3) {
    brush.mass(brushName, color, {
      precision: Number(cfg.massPrecision) || 0.7,
      strength: Number(cfg.massStrength) || 0.55,
      gradient: Number(cfg.massGradient) || 0,
      outline: Boolean(cfg.massOutline),
    });
  }

  // Polygon fills if enabled
  if ((cfg.fillEnabled || cfg.hatchEnabled || cfg.massEnabled) && points.length >= 3) {
    const polyVerts = points.map((p) => [p[0], p[1]]);
    brush.noStroke();
    brush.polygon(polyVerts);
  }

  // Main stroke using native p5.brush spline / beginStroke
  brush.set(brushName, color, weight);
  if (points.length === 1) {
    brush.circle(points[0][0], points[0][1], Math.max(1, weight * 2));
  } else if (cfg.useSpline !== false && points.length >= 3) {
    brush.spline(points, Math.max(0, Math.min(1, Number(cfg.splineTightness) || 0.45)));
  } else {
    brush.beginStroke('curve', points[0][0], points[0][1]);
    for (let i = 1; i < points.length; i++) {
      const dx = points[i][0] - points[i - 1][0];
      const dy = points[i][1] - points[i - 1][1];
      const angle = (Math.atan2(dy, dx) * 180) / Math.PI;
      const dist = Math.hypot(dx, dy);
      if (dist > 0.01) brush.move(angle, dist, points[i][2]);
    }
    brush.endStroke(0, points[points.length - 1][2]);
  }

  brush.pop();
  brush.render();

  const gl = canvas.getContext('webgl2');
  const rgba = new Uint8Array(width * height * 4);
  if (gl) {
    gl.readPixels(0, 0, width, height, gl.RGBA, gl.UNSIGNED_BYTE, rgba);
    // Flip Y from WebGL bottom-left origin to top-left RGBA8.
    const rowBytes = width * 4;
    const tmp = new Uint8Array(rowBytes);
    for (let y = 0; y < height >> 1; y++) {
      const top = y * rowBytes;
      const bot = (height - 1 - y) * rowBytes;
      tmp.set(rgba.subarray(top, top + rowBytes));
      rgba.copyWithin(top, bot, bot + rowBytes);
      rgba.set(tmp, bot);
    }
  }
  return rgba;
}
