//! C-ABI and raw WebAssembly bridge for `reearth/hokusai`.
//!
//! Exposes a single dependency-free ABI that compiles identically to:
//! - `wasm32-unknown-unknown` (no `wasm-bindgen` required; loaded directly by
//!   `WebAssembly.instantiate` on Flutter Web / Cloudflare Pages)
//! - native shared library (`varian_hokusai_bridge.dll` / `.so` / `.dylib`)
//!   loaded via `dart:ffi` on Windows, Android, Linux, macOS, and iOS.

#![allow(clippy::missing_safety_doc)]

use std::alloc::{alloc, dealloc, Layout};
use std::slice;

use hokusai_brush as myb;
use hokusai_core::color::linear_to_srgb;
use hokusai_core::tile::TILE_SIZE;
use hokusai_core::{fix15, Brush, BrushSetting, BrushState};
use hokusai_tile_mem::MemSurface;

pub const HOKUSAI_BRIDGE_ABI_VERSION: u32 = 1;

pub struct HokusaiBrushHandle {
    inner: Brush,
}

pub struct HokusaiCanvasHandle {
    surface: MemSurface,
    state: BrushState,
    width: u32,
    height: u32,
    pixels: Vec<u8>,
}

#[no_mangle]
pub extern "C" fn hokusai_bridge_abi_version() -> u32 {
    HOKUSAI_BRIDGE_ABI_VERSION
}

#[no_mangle]
pub extern "C" fn hokusai_alloc(len: usize) -> *mut u8 {
    if len == 0 {
        return std::ptr::null_mut();
    }
    let Ok(layout) = Layout::from_size_align(len, 8) else {
        return std::ptr::null_mut();
    };
    unsafe { alloc(layout) }
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_dealloc(ptr: *mut u8, len: usize) {
    if ptr.is_null() || len == 0 {
        return;
    }
    if let Ok(layout) = Layout::from_size_align(len, 8) {
        dealloc(ptr, layout);
    }
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_brush_from_myb(
    json_ptr: *const u8,
    json_len: usize,
) -> *mut HokusaiBrushHandle {
    if json_ptr.is_null() || json_len == 0 {
        return std::ptr::null_mut();
    }
    let bytes = slice::from_raw_parts(json_ptr, json_len);
    let Ok(json_str) = std::str::from_utf8(bytes) else {
        return std::ptr::null_mut();
    };
    let Ok(inner) = myb::from_str(json_str) else {
        return std::ptr::null_mut();
    };
    Box::into_raw(Box::new(HokusaiBrushHandle { inner }))
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_brush_set_color_hsv(
    brush: *mut HokusaiBrushHandle,
    h: f32,
    s: f32,
    v: f32,
) {
    if brush.is_null() {
        return;
    }
    let b = &mut (*brush).inner;
    b.get_mut(BrushSetting::ColorH).base_value = h;
    b.get_mut(BrushSetting::ColorS).base_value = s;
    b.get_mut(BrushSetting::ColorV).base_value = v;
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_brush_set_radius_log(
    brush: *mut HokusaiBrushHandle,
    log2_radius: f32,
) {
    if brush.is_null() {
        return;
    }
    (*brush).inner.get_mut(BrushSetting::Radius).base_value = log2_radius;
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_brush_free(brush: *mut HokusaiBrushHandle) {
    if !brush.is_null() {
        drop(Box::from_raw(brush));
    }
}

#[no_mangle]
pub extern "C" fn hokusai_canvas_new(width: u32, height: u32) -> *mut HokusaiCanvasHandle {
    let pixel_bytes = match width
        .checked_mul(height)
        .and_then(|n| n.checked_mul(4))
    {
        Some(n) if n > 0 => n as usize,
        _ => return std::ptr::null_mut(),
    };
    Box::into_raw(Box::new(HokusaiCanvasHandle {
        surface: MemSurface::new(),
        state: BrushState::default(),
        width,
        height,
        pixels: vec![0u8; pixel_bytes],
    }))
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_clear(canvas: *mut HokusaiCanvasHandle) {
    if canvas.is_null() {
        return;
    }
    let c = &mut *canvas;
    c.surface = MemSurface::new();
    c.state.reset();
    c.pixels.fill(0);
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_stroke_to(
    canvas: *mut HokusaiCanvasHandle,
    brush: *const HokusaiBrushHandle,
    x: f32,
    y: f32,
    pressure: f32,
    xtilt: f32,
    ytilt: f32,
    dtime: f64,
) {
    if canvas.is_null() || brush.is_null() {
        return;
    }
    let c = &mut *canvas;
    let b = &(*brush).inner;
    b.stroke_to(&mut c.state, &mut c.surface, x, y, pressure, xtilt, ytilt, dtime);
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_finish_stroke(
    canvas: *mut HokusaiCanvasHandle,
    brush: *const HokusaiBrushHandle,
) {
    if canvas.is_null() || brush.is_null() {
        return;
    }
    let c = &mut *canvas;
    (*brush).inner.finish_stroke(&mut c.state, &mut c.surface);
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_reset_stroke(canvas: *mut HokusaiCanvasHandle) {
    if canvas.is_null() {
        return;
    }
    (*canvas).state.reset();
}

/// Flattens the tiled fix15 surface into straight sRGB RGBA8 bytes with
/// transparent background (`transparent = 1`) or opaque white (`transparent = 0`).
/// Returns the byte length written (`width * height * 4`).
#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_flush_rgba(
    canvas: *mut HokusaiCanvasHandle,
    transparent: u32,
) -> usize {
    if canvas.is_null() {
        return 0;
    }
    let c = &mut *canvas;
    flatten_surface(&c.surface, c.width, c.height, transparent != 0, &mut c.pixels);
    c.pixels.len()
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_pixels_ptr(canvas: *const HokusaiCanvasHandle) -> *const u8 {
    if canvas.is_null() {
        return std::ptr::null();
    }
    (*canvas).pixels.as_ptr()
}

#[no_mangle]
pub unsafe extern "C" fn hokusai_canvas_free(canvas: *mut HokusaiCanvasHandle) {
    if !canvas.is_null() {
        drop(Box::from_raw(canvas));
    }
}

/// One-shot convenience API: parses a `.myb` JSON document, runs a full
/// stroke from packed `f32` tuples `[x, y, pressure, xtilt, ytilt, dtime]`,
/// and writes straight sRGB RGBA8 pixels into `out_ptr`.
///
/// Returns `1` on success, `0` on invalid input or parse error.
#[no_mangle]
pub unsafe extern "C" fn hokusai_render_myb_stroke_rgba(
    json_ptr: *const u8,
    json_len: usize,
    points_ptr: *const f32,
    point_count: usize,
    width: u32,
    height: u32,
    color_h: f32,
    color_s: f32,
    color_v: f32,
    radius_log: f32,
    override_radius: u32,
    transparent: u32,
    out_ptr: *mut u8,
    out_len: usize,
) -> u32 {
    if json_ptr.is_null()
        || json_len == 0
        || points_ptr.is_null()
        || point_count == 0
        || out_ptr.is_null()
    {
        return 0;
    }
    let expected = match width
        .checked_mul(height)
        .and_then(|n| n.checked_mul(4))
    {
        Some(n) => n as usize,
        None => return 0,
    };
    if out_len < expected {
        return 0;
    }
    let json_bytes = slice::from_raw_parts(json_ptr, json_len);
    let Ok(json_str) = std::str::from_utf8(json_bytes) else {
        return 0;
    };
    let Ok(mut brush) = myb::from_str(json_str) else {
        return 0;
    };
    brush.get_mut(BrushSetting::ColorH).base_value = color_h;
    brush.get_mut(BrushSetting::ColorS).base_value = color_s;
    brush.get_mut(BrushSetting::ColorV).base_value = color_v;
    if override_radius != 0 {
        brush.get_mut(BrushSetting::Radius).base_value = radius_log;
    }
    let mut surface = MemSurface::new();
    let mut state = BrushState::default();
    let pts = slice::from_raw_parts(points_ptr, point_count * 6);
    for i in 0..point_count {
        let base = i * 6;
        let x = pts[base];
        let y = pts[base + 1];
        let pressure = pts[base + 2];
        let xtilt = pts[base + 3];
        let ytilt = pts[base + 4];
        let dtime = pts[base + 5] as f64;
        brush.stroke_to(&mut state, &mut surface, x, y, pressure, xtilt, ytilt, dtime);
    }
    brush.finish_stroke(&mut state, &mut surface);
    let out = slice::from_raw_parts_mut(out_ptr, expected);
    flatten_surface(&surface, width, height, transparent != 0, out);
    1
}

fn flatten_surface(surface: &MemSurface, w: u32, h: u32, transparent: bool, out: &mut [u8]) {
    if transparent {
        out.fill(0);
    } else {
        out.fill(255);
    }
    let ts = TILE_SIZE as i32;
    let tiles_x = (w as i32 + ts - 1) / ts;
    let tiles_y = (h as i32 + ts - 1) / ts;

    for ty in 0..tiles_y {
        for tx in 0..tiles_x {
            let Some(tile) = surface.tile(tx, ty) else {
                continue;
            };
            for ly in 0..TILE_SIZE {
                for lx in 0..TILE_SIZE {
                    let wx = tx * ts + lx as i32;
                    let wy = ty * ts + ly as i32;
                    if wx < 0 || wy < 0 || wx >= w as i32 || wy >= h as i32 {
                        continue;
                    }
                    let p = tile[ly][lx];
                    let a = fix15::to_f32(p[3]).clamp(0.0, 1.0);
                    if a <= 0.0001 {
                        continue;
                    }
                    let r = (fix15::to_f32(p[0]) / a).clamp(0.0, 1.0);
                    let g = (fix15::to_f32(p[1]) / a).clamp(0.0, 1.0);
                    let b = (fix15::to_f32(p[2]) / a).clamp(0.0, 1.0);
                    let idx = ((wy as u32 * w + wx as u32) * 4) as usize;
                    if transparent {
                        out[idx] = (linear_to_srgb(r).clamp(0.0, 1.0) * 255.0).round() as u8;
                        out[idx + 1] = (linear_to_srgb(g).clamp(0.0, 1.0) * 255.0).round() as u8;
                        out[idx + 2] = (linear_to_srgb(b).clamp(0.0, 1.0) * 255.0).round() as u8;
                        out[idx + 3] = (a * 255.0).round() as u8;
                    } else {
                        let or = r * a + (1.0 - a);
                        let og = g * a + (1.0 - a);
                        let ob = b * a + (1.0 - a);
                        out[idx] = (linear_to_srgb(or).clamp(0.0, 1.0) * 255.0).round() as u8;
                        out[idx + 1] = (linear_to_srgb(og).clamp(0.0, 1.0) * 255.0).round() as u8;
                        out[idx + 2] = (linear_to_srgb(ob).clamp(0.0, 1.0) * 255.0).round() as u8;
                        out[idx + 3] = 255;
                    }
                }
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn renders_myb_stroke_into_rgba_pixels() {
        let myb = r#"{
            "version": 3,
            "settings": {
                "radius_logarithmic": { "base_value": 1.6, "inputs": {} },
                "hardness": { "base_value": 0.85, "inputs": {} },
                "opaque": { "base_value": 0.95, "inputs": {} }
            }
        }"#;
        let pts: Vec<f32> = vec![
            16.0, 32.0, 0.4, 0.0, 0.0, 0.016,
            32.0, 32.0, 0.8, 0.1, 0.0, 0.016,
            48.0, 32.0, 0.9, 0.2, 0.0, 0.016,
        ];
        let mut out = vec![0u8; 64 * 64 * 4];
        let ok = unsafe {
            hokusai_render_myb_stroke_rgba(
                myb.as_ptr(),
                myb.len(),
                pts.as_ptr(),
                3,
                64,
                64,
                0.6,
                0.85,
                0.9,
                0.0,
                0,
                1,
                out.as_mut_ptr(),
                out.len(),
            )
        };
        assert_eq!(ok, 1);
        assert!(out.chunks_exact(4).any(|px| px[3] > 0));
    }
}
