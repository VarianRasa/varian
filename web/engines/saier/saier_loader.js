// Thin raw-WASM loader for the upstream zero-dependency Saier Rust kernel.

let _instancePromise = null;

export function loadSaier(wasmUrl = 'engines/saier/saier_wasm.wasm') {
  if (!_instancePromise) {
    _instancePromise = (async () => {
      const response = await fetch(wasmUrl);
      if (!response.ok) {
        throw new Error(`Failed to fetch Saier WASM (${response.status})`);
      }
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes, {});
      return instance.exports;
    })();
  }
  return _instancePromise;
}

function writeDabParams(view, ptr, p) {
  view.setFloat64(ptr + 0, p.dabX, true);
  view.setFloat64(ptr + 8, p.dabY, true);
  view.setFloat64(ptr + 16, p.radius, true);
  view.setFloat64(ptr + 24, p.cosRot, true);
  view.setFloat64(ptr + 32, p.sinRot, true);
  view.setFloat64(ptr + 40, p.roundness, true);
  view.setFloat64(ptr + 48, p.hardness, true);
  view.setFloat64(ptr + 56, p.coverageAlpha, true);
  view.setFloat64(ptr + 64, p.dabR, true);
  view.setFloat64(ptr + 72, p.dabG, true);
  view.setFloat64(ptr + 80, p.dabB, true);
  view.setFloat64(ptr + 88, p.tipTexStrength || 0, true);
  view.setFloat64(ptr + 96, p.wetEdge || 0, true);
  view.setFloat64(ptr + 104, p.paperStrength || 0, true);
  view.setFloat64(ptr + 112, p.paperScale || 1, true);
  view.setFloat64(ptr + 120, p.paperTexScale || 1, true);
  view.setFloat64(ptr + 128, p.paperContrast || 1, true);
  view.setFloat64(ptr + 136, p.paperMin || 0, true);
  view.setInt32(ptr + 144, p.originX || 0, true);
  view.setInt32(ptr + 148, p.originY || 0, true);
  view.setUint32(ptr + 152, p.width, true);
  view.setUint32(ptr + 156, p.height, true);
  view.setUint32(ptr + 160, p.modeFlags || 0, true);
  view.setUint32(ptr + 164, p.tipShape || 0, true);
  view.setInt32(ptr + 168, p.tipSeed || 42, true);
  view.setUint32(ptr + 172, p.tipBmpW || 0, true);
  view.setUint32(ptr + 176, p.tipBmpH || 0, true);
  view.setUint32(ptr + 180, p.paperKind || 0, true);
  view.setInt32(ptr + 184, p.paperSeed || 42, true);
  view.setUint32(ptr + 188, p.paperBmpW || 0, true);
  view.setUint32(ptr + 192, p.paperBmpH || 0, true);
  view.setUint32(ptr + 196, 0, true);
}

export async function rasterizeDabRgba(params, rgbaBuffer, tipBmp, paperBmp, wasmUrl) {
  const exports = await loadSaier(wasmUrl);
  const paramsPtr = exports.saier_wasm_alloc(200);
  const bufLen = rgbaBuffer.byteLength;
  const bufPtr = exports.saier_wasm_alloc(bufLen);
  const tipLen = tipBmp ? tipBmp.byteLength : 0;
  const paperLen = paperBmp ? paperBmp.byteLength : 0;
  const tipPtr = tipLen ? exports.saier_wasm_alloc(tipLen) : 0;
  const paperPtr = paperLen ? exports.saier_wasm_alloc(paperLen) : 0;
  try {
    writeDabParams(new DataView(exports.memory.buffer), paramsPtr, params);
    new Uint8Array(exports.memory.buffer, bufPtr, bufLen).set(rgbaBuffer);
    if (tipPtr) new Uint8Array(exports.memory.buffer, tipPtr, tipLen).set(tipBmp);
    if (paperPtr) new Uint8Array(exports.memory.buffer, paperPtr, paperLen).set(paperBmp);
    exports.saier_wasm_rasterize_dab_rgba8(paramsPtr, bufPtr, tipPtr, paperPtr);
    return new Uint8Array(exports.memory.buffer.slice(bufPtr, bufPtr + bufLen));
  } finally {
    exports.saier_wasm_dealloc(paramsPtr, 200);
    exports.saier_wasm_dealloc(bufPtr, bufLen);
    if (tipPtr) exports.saier_wasm_dealloc(tipPtr, tipLen);
    if (paperPtr) exports.saier_wasm_dealloc(paperPtr, paperLen);
  }
}

export async function sampleRegionRgba(params, rgbaBuffer, tipBmp, paperBmp, wasmUrl) {
  const exports = await loadSaier(wasmUrl);
  const paramsPtr = exports.saier_wasm_alloc(200);
  const bufLen = rgbaBuffer.byteLength;
  const bufPtr = exports.saier_wasm_alloc(bufLen);
  const outPtr = exports.saier_wasm_alloc(32);
  const tipLen = tipBmp ? tipBmp.byteLength : 0;
  const paperLen = paperBmp ? paperBmp.byteLength : 0;
  const tipPtr = tipLen ? exports.saier_wasm_alloc(tipLen) : 0;
  const paperPtr = paperLen ? exports.saier_wasm_alloc(paperLen) : 0;
  try {
    writeDabParams(new DataView(exports.memory.buffer), paramsPtr, params);
    new Uint8Array(exports.memory.buffer, bufPtr, bufLen).set(rgbaBuffer);
    if (tipPtr) new Uint8Array(exports.memory.buffer, tipPtr, tipLen).set(tipBmp);
    if (paperPtr) new Uint8Array(exports.memory.buffer, paperPtr, paperLen).set(paperBmp);
    exports.saier_wasm_sample_region_rgba8(paramsPtr, bufPtr, tipPtr, paperPtr, outPtr);
    return Array.from(new Float64Array(exports.memory.buffer.slice(outPtr, outPtr + 32)));
  } finally {
    exports.saier_wasm_dealloc(paramsPtr, 200);
    exports.saier_wasm_dealloc(bufPtr, bufLen);
    exports.saier_wasm_dealloc(outPtr, 32);
    if (tipPtr) exports.saier_wasm_dealloc(tipPtr, tipLen);
    if (paperPtr) exports.saier_wasm_dealloc(paperPtr, paperLen);
  }
}
