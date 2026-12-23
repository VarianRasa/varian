// Thin raw-WASM loader for Varian's Rust CapyCanvas bridge (`layer-core` + `layer-engine`).
// Provides minimal shims for the 7 wasm-bindgen stub imports emitted transitively
// by `uuid`/`web-time` inside `layer-core` so no wasm-bindgen glue file is needed.

let _instancePromise = null;

function createImports(getInstance) {
  const noop = () => {};
  const externrefTable = new WebAssembly.Table({
    element: 'externref',
    initial: 16,
  });
  return {
    __wbindgen_placeholder__: {
      __wbindgen_object_drop_ref: noop,
      __wbindgen_describe: noop,
      __wbg___wbindgen_jspi_spawn_poll_30cbea9b93b9cd24: () => 0,
      __wbg___wbindgen_throw_4c88d8bf264fd984: (ptr, len) => {
        const inst = getInstance();
        if (inst && inst.exports && inst.exports.memory) {
          const msg = new TextDecoder().decode(
            new Uint8Array(inst.exports.memory.buffer, ptr, len)
          );
          throw new Error(`CapyCanvas WASM: ${msg}`);
        }
        throw new Error('CapyCanvas WASM trap');
      },
    },
    __wbindgen_externref_xform__: {
      __wbindgen_externref_statics_end: () => 0,
      __wbindgen_externref_table_set_null: (idx) => {
        if (idx >= 0 && idx < externrefTable.length) externrefTable.set(idx, null);
      },
      __wbindgen_externref_table_grow: (delta) => externrefTable.grow(delta),
    },
  };
}

export function loadCapyCanvas(wasmUrl = 'engines/capycanvas/capycanvas_bridge.wasm') {
  if (!_instancePromise) {
    _instancePromise = (async () => {
      const response = await fetch(wasmUrl);
      if (!response.ok) {
        throw new Error(`Failed to fetch CapyCanvas WASM (${response.status})`);
      }
      const bytes = await response.arrayBuffer();
      let instanceRef = null;
      const { instance } = await WebAssembly.instantiate(
        bytes,
        createImports(() => instanceRef)
      );
      instanceRef = instance;
      return instance.exports;
    })();
  }
  return _instancePromise;
}

export async function renderPresetStrokeRgba({
  presetId,
  points,
  width,
  height,
  diameter,
  opacity,
  colorR,
  colorG,
  colorB,
  isEraser = false,
  wasmUrl,
}) {
  const exports = await loadCapyCanvas(wasmUrl);
  const pointCount = Math.floor(points.length / 6);
  const ptsBytes = pointCount * 6 * 4;
  const outBytes = width * height * 4;
  const ptsPtr = exports.capy_alloc(ptsBytes);
  const outPtr = exports.capy_alloc(outBytes);
  try {
    new Float32Array(exports.memory.buffer, ptsPtr, pointCount * 6).set(points);
    const dabs = exports.capy_render_preset_stroke_rgba(
      presetId,
      ptsPtr,
      pointCount,
      width,
      height,
      diameter,
      opacity,
      colorR,
      colorG,
      colorB,
      isEraser ? 1 : 0,
      outPtr,
      outBytes
    );
    if (!dabs) return null;
    return new Uint8Array(exports.memory.buffer.slice(outPtr, outPtr + outBytes));
  } finally {
    exports.capy_dealloc(ptsPtr, ptsBytes);
    exports.capy_dealloc(outPtr, outBytes);
  }
}
