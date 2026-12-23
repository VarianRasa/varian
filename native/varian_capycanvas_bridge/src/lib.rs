//! C-ABI and raw WebAssembly bridge for `capyatelier/capycanvas`.
//!
//! Uses CapyCanvas's real portable Rust engine (`layer-core` + `layer-render`
//! + `layer-engine`), giving access to all 141 built-in `DefaultBrushPreset`
//! definitions and `DabGenerator::generate` contact evaluation on both Web
//! (raw WebAssembly) and native desktop/mobile (`dart:ffi`).

#![allow(clippy::missing_safety_doc)]

use std::alloc::{alloc, dealloc, Layout};
use std::slice;

use layer_core::authored::PaintHandle;
use layer_core::color::rgb::RgbSpace;
use layer_core::{
    default_brush, DefaultBrushPreset, Point, SourceTarget, Stroke, StrokeId, StrokePoint,
    StrokeTool,
};
use layer_engine::DabGenerator;
use layer_render::Dab;

pub const CAPY_BRIDGE_ABI_VERSION: u32 = 1;

#[unsafe(no_mangle)]
pub extern "C" fn capy_bridge_abi_version() -> u32 {
    CAPY_BRIDGE_ABI_VERSION
}

#[unsafe(no_mangle)]
pub extern "C" fn capy_preset_count() -> u32 {
    DefaultBrushPreset::ALL.len() as u32
}

#[unsafe(no_mangle)]
pub extern "C" fn capy_alloc(len: usize) -> *mut u8 {
    if len == 0 {
        return std::ptr::null_mut();
    }
    let Ok(layout) = Layout::from_size_align(len, 8) else {
        return std::ptr::null_mut();
    };
    unsafe { alloc(layout) }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn capy_dealloc(ptr: *mut u8, len: usize) {
    if ptr.is_null() || len == 0 {
        return;
    }
    if let Ok(layout) = Layout::from_size_align(len, 8) {
        unsafe { dealloc(ptr, layout) };
    }
}

fn srgb_to_linear(c: f32) -> f32 {
    let c = c.clamp(0.0, 1.0);
    if c <= 0.04045 {
        c / 12.92
    } else {
        ((c + 0.055) / 1.055).powf(2.4)
    }
}

fn linear_to_srgb(c: f32) -> f32 {
    let c = c.clamp(0.0, 1.0);
    if c <= 0.003_130_8 {
        c * 12.92
    } else {
        1.055 * c.powf(1.0 / 2.4) - 0.055
    }
}

fn preset_from_id(preset_id: u32) -> Option<DefaultBrushPreset> {
    DefaultBrushPreset::ALL
        .iter()
        .copied()
        .find(|p| *p as u32 == preset_id)
}

/// Evaluates a CapyCanvas stroke using the real `DabGenerator::generate` and
/// rasterizes the resulting elliptical contacts directly to straight sRGB RGBA8.
///
/// Each point tuple in `points_ptr` holds 6 `f32` values:
/// `[x, y, pressure, tilt_x_rad, tilt_y_rad, elapsed_ms]`.
///
/// Returns the number of generated dabs on success, or `0` on failure.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn capy_render_preset_stroke_rgba(
    preset_id: u32,
    points_ptr: *const f32,
    point_count: usize,
    width: u32,
    height: u32,
    diameter: f32,
    opacity: f32,
    color_r: f32,
    color_g: f32,
    color_b: f32,
    is_eraser: u32,
    out_ptr: *mut u8,
    out_len: usize,
) -> u32 {
    if points_ptr.is_null() || point_count == 0 || out_ptr.is_null() {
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

    let preset = preset_from_id(preset_id).unwrap_or(DefaultBrushPreset::GPen);
    let mut brush = default_brush(preset);
    if diameter > 0.1 {
        brush.diameter = diameter;
    }
    brush.opacity = opacity.clamp(0.01, 1.0);
    brush.color_rgba_linear = [
        srgb_to_linear(color_r),
        srgb_to_linear(color_g),
        srgb_to_linear(color_b),
        1.0,
    ];

    let raw = unsafe { slice::from_raw_parts(points_ptr, point_count * 6) };
    let mut points = Vec::with_capacity(point_count);
    for i in 0..point_count {
        let base = i * 6;
        let x = raw[base];
        let y = raw[base + 1];
        let pressure = raw[base + 2].clamp(0.0, 1.0);
        let tilt_x = raw[base + 3];
        let tilt_y = raw[base + 4];
        let elapsed_micros = (raw[base + 5].max(0.0) * 1000.0) as u32;
        points.push(StrokePoint {
            position: Point { x, y },
            pressure,
            tilt: [tilt_x, tilt_y],
            twist: 0.0,
            elapsed_micros,
        });
    }

    let tool = if is_eraser != 0 {
        StrokeTool::Eraser
    } else {
        StrokeTool::Brush
    };
    let Ok(stroke) = Stroke::new(
        StrokeId(1),
        SourceTarget::Paint(PaintHandle::from_index(1)),
        tool,
        brush,
        points,
    ) else {
        return 0;
    };

    let mut dabs: Vec<Dab> = Vec::new();
    DabGenerator::generate(&stroke, RgbSpace::Srgb, &mut dabs);

    let out = unsafe { slice::from_raw_parts_mut(out_ptr, expected) };
    out.fill(0);
    let w = width as i32;
    let h = height as i32;

    for dab in &dabs {
        let rx = dab.radii[0].max(0.4);
        let ry = dab.radii[1].max(0.4);
        let bound = rx.max(ry).ceil() as i32;
        let min_x = (dab.center.x.floor() as i32 - bound).max(0);
        let max_x = (dab.center.x.ceil() as i32 + bound).min(w - 1);
        let min_y = (dab.center.y.floor() as i32 - bound).max(0);
        let max_y = (dab.center.y.ceil() as i32 + bound).min(h - 1);
        let cos = dab.rotation[0];
        let sin = dab.rotation[1];
        let hardness = dab.hardness.clamp(0.0, 0.999);
        let sr = dab.color_rgba_linear[0].clamp(0.0, 1.0);
        let sg = dab.color_rgba_linear[1].clamp(0.0, 1.0);
        let sb = dab.color_rgba_linear[2].clamp(0.0, 1.0);
        let sa = (dab.color_rgba_linear[3] * dab.flow).clamp(0.0, 1.0);
        if sa <= 0.001 {
            continue;
        }

        for py in min_y..=max_y {
            let dy = py as f32 + 0.5 - dab.center.y;
            for px in min_x..=max_x {
                let dx = px as f32 + 0.5 - dab.center.x;
                let lx = (dx * cos + dy * sin) / rx;
                let ly = (-dx * sin + dy * cos) / ry;
                let dist = (lx * lx + ly * ly).sqrt();
                if dist > 1.0 {
                    continue;
                }
                let falloff = if hardness >= 0.98 {
                    1.0
                } else {
                    (1.0 - ((dist - hardness) / (1.0 - hardness).max(0.02)).clamp(0.0, 1.0))
                        .clamp(0.0, 1.0)
                };
                let src_a = (sa * falloff).clamp(0.0, 1.0);
                if src_a <= 0.001 {
                    continue;
                }
                let idx = ((py * w + px) * 4) as usize;
                let dst_a = out[idx + 3] as f32 / 255.0;
                if is_eraser != 0 {
                    out[idx + 3] = ((dst_a * (1.0 - src_a)).clamp(0.0, 1.0) * 255.0).round() as u8;
                } else {
                    let dr = srgb_to_linear(out[idx] as f32 / 255.0);
                    let dg = srgb_to_linear(out[idx + 1] as f32 / 255.0);
                    let db = srgb_to_linear(out[idx + 2] as f32 / 255.0);
                    let out_a = src_a + dst_a * (1.0 - src_a);
                    if out_a <= 0.0001 {
                        continue;
                    }
                    let out_r = (sr * src_a + dr * dst_a * (1.0 - src_a)) / out_a;
                    let out_g = (sg * src_a + dg * dst_a * (1.0 - src_a)) / out_a;
                    let out_b = (sb * src_a + db * dst_a * (1.0 - src_a)) / out_a;
                    out[idx] = (linear_to_srgb(out_r) * 255.0).round() as u8;
                    out[idx + 1] = (linear_to_srgb(out_g) * 255.0).round() as u8;
                    out[idx + 2] = (linear_to_srgb(out_b) * 255.0).round() as u8;
                    out[idx + 3] = (out_a * 255.0).round() as u8;
                }
            }
        }
    }
    dabs.len() as u32
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn evaluates_capycanvas_gpen_and_watercolor_presets() {
        assert_eq!(capy_preset_count(), 141);
        let pts: Vec<f32> = vec![
            12.0, 32.0, 0.3, 0.0, 0.0, 0.0,
            32.0, 32.0, 0.85, 0.1, 0.0, 16.0,
            52.0, 32.0, 0.5, 0.15, 0.0, 32.0,
        ];
        let mut out = vec![0u8; 64 * 64 * 4];
        for id in [DefaultBrushPreset::GPen as u32, DefaultBrushPreset::WatercolorWash as u32] {
            let count = unsafe {
                capy_render_preset_stroke_rgba(
                    id,
                    pts.as_ptr(),
                    3,
                    64,
                    64,
                    14.0,
                    0.95,
                    0.1,
                    0.25,
                    0.8,
                    0,
                    out.as_mut_ptr(),
                    out.len(),
                )
            };
            assert!(count > 0, "preset {id} produced zero dabs");
            assert!(out.chunks_exact(4).any(|px| px[3] > 0));
        }
    }
}
