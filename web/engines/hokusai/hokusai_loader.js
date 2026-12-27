// Thin raw-WASM loader for Varian's Rust Hokusai/libmypaint bridge.
// Uses zero wasm-bindgen glue: instantiates `hokusai_bridge.wasm` directly.

let _instancePromise = null;

export function loadHokusai(wasmUrl = 'engines/hokusai/hokusai_bridge.wasm') {
  if (!_instancePromise) {
    _instancePromise = (async () => {
      const response = await fetch(wasmUrl);
      if (!response.ok) {
        throw new Error(`Failed to fetch Hokusai WASM (${response.status})`);
      }
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes, {});
      return instance.exports;
    })();
  }
  return _instancePromise;
}

export async function renderMybStrokeRgba({
  mybJson,
  points,
  width,
  height,
  colorH,
  colorS,
  colorV,
  radiusLog = 0,
  overrideRadius = false,
  transparent = true,
  wasmUrl,
}) {
  const exports = await loadHokusai(wasmUrl);
  const enc = new TextEncoder();
  const jsonBytes = enc.encode(typeof mybJson === 'string' ? mybJson : JSON.stringify(mybJson));
  const pointCount = Math.floor(points.length / 6);
  const ptsBytes = pointCount * 6 * 4;
  const outBytes = width * height * 4;

  const jsonPtr = exports.hokusai_alloc(jsonBytes.length);
  const ptsPtr = exports.hokusai_alloc(ptsBytes);
  const outPtr = exports.hokusai_alloc(outBytes);
  try {
    new Uint8Array(exports.memory.buffer, jsonPtr, jsonBytes.length).set(jsonBytes);
    new Float32Array(exports.memory.buffer, ptsPtr, pointCount * 6).set(points);
    const ok = exports.hokusai_render_myb_stroke_rgba(
      jsonPtr,
      jsonBytes.length,
      ptsPtr,
      pointCount,
      width,
      height,
      colorH,
      colorS,
      colorV,
      radiusLog,
      overrideRadius ? 1 : 0,
      transparent ? 1 : 0,
      outPtr,
      outBytes
    );
    if (!ok) return null;
    return new Uint8Array(exports.memory.buffer.slice(outPtr, outPtr + outBytes));
  } finally {
    exports.hokusai_dealloc(jsonPtr, jsonBytes.length);
    exports.hokusai_dealloc(ptsPtr, ptsBytes);
    exports.hokusai_dealloc(outPtr, outBytes);
  }
}
