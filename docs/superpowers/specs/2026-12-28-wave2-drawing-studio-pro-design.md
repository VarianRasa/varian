# Wave 2 — Drawing Studio Pro Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Depends On:** Wave 0 (`VideoExportWorker`, `StudioHostDelegate`), Wave 1 (`VectorPathPayload` Bezier fitting)
**Target Platforms:** Web + Windows Desktop Parity + Supabase Backend

---

## 1. Goals & Scope

Eliminate raster data loss, unlock live native brush compositing across Web and Windows release builds, break the 5 MB Web localStorage ceiling, decode real pro brush formats & 256-LUT adjustments, wire persistent MP4/WebM timelapse export into Wave 0's `VideoExportWorker`, and connect Drawing Studio directly to Canvas, Motion Studio, Decks, and Atelier:

1. **Durable Per-Layer Tiled Raster Backing Store & Tile-Diff Undo:**
   - Add optional `rasterBackingRef` (durable `RasterAssetStore` key) and `rasterBackingBase64` fallback on `DrawingLayer` (`lib/domain/models/drawing_paper_payload.dart`), plus `layerId`, `liquify`, and `filter` kinds on `RasterEditOperation`.
   - Maintain per-layer `Map<String, TiledRasterSurface>` inside `DrawingStudioNotifier`, routing `applyLiquifyStep`/`commitLiquifyStroke`, Smudge, Blur, Warp, and `applyRasterFilter` into the active layer's `TiledRasterSurface`, persisting dirty layers into `DrawingPaperPayload` + `RasterAssetStore` so edits survive reload/reorder/export, and recording sparse tile-diff undo/redo snapshots (`snapshotTiles`/`restoreTiles`) instead of cloning dense full-canvas buffers.
   - Composite per-layer raster backing inside `LayerCompositorService` and `DrawingPaperRenderer` so live preview, reload, and export match 1:1.
2. **Live Native Brush Pipeline Parity & Windows DLL Bundling:**
   - Install `windows/engines/` DLLs (`saier_wasm.dll`, `varian_capycanvas_bridge.dll`, `varian_hokusai_bridge.dll`) in `windows/CMakeLists.txt` into `${INSTALL_BUNDLE_LIB_DIR}/engines` so Windows release builds resolve them out-of-the-box.
   - Fix `DrawingPaperRenderer.buildRenderedRasterPreview` so native-rendered strokes composite cleanly with `layer.blendMode`, `clipToBelow`, `alphaLocked`, `hasMask`/`maskEnabled`, `effects`, `gradients`, embedded images, and `LayerType.adjustment`.
   - Update `StudioCanvasPainter` / `_syncRasterImages` to trigger raster compositing whenever any layer carries durable raster backing and honor active layer blend/clip/alpha-lock during live stroke previews.
3. **Web IndexedDB Raster Storage (`raster_asset_store_web.dart`):**
   - Add `if (dart.library.js_interop) 'raster_asset_store_web.dart'` in `lib/features/drawing_paper/domain/services/raster_asset_store.dart`, storing raw `Uint8List` raster assets in IndexedDB (`varian-raster-assets` / `rasters`, matching `file_artifact_store_web.dart`) with safe fallback to in-memory/SharedPreferences if IndexedDB is blocked in private mode.
4. **Real `.abr` / `.brushset` / `.kpp` Tip & Grain Decoder + 256-LUT Curves & GradientMap:**
   - Upgrade `BrushFormatImporter` to decode real Photoshop `.abr` (v1/v2/v6/v10 sampled brush tips with RLE PackBits & raw grayscale → PNG `SaierBrushBitmapAsset`), Procreate `.brush`/`.brushset` (`Shape.png`/`Grain.png` + `Brush.archive` XML/bplist parameter parsing), and Krita `.kpp` (PNG `tEXt`/`zTXt` XML preset metadata + embedded PNG tip bitmap).
   - Upgrade `AdjustmentFilterService` to generate true 256-entry RGB LUTs (monotone cubic spline for Curves across control points; multi-stop interpolation for GradientMap) and apply them consistently across `DrawingPaperRenderer` and raster preview baking.
5. **Persistent MP4/WebM Timelapse via Wave 0 `VideoExportWorker`:**
   - Upgrade `TimelapseRecorder` to persist compact frame snapshots via `RasterAssetStore` (surviving studio exit/reopen and capturing raster/liquify/filter edits) and wire `TimelapsePlaybackDialog` to Wave 0's `VideoExportWorker` (`mp4`/`webm` with live capability probe, progress, cancellation, and GIF/PNG fallback).
6. **Cross-Studio Bridges (`DrawingStudioBridgeService`):**
   - **Drawing → Motion Studio:** Export visible layers or Animation Assist frames as staggered cel tracks (`NodeMotionTrack` with `startTime`/`endTime` at `animationFps`, `celModeEnabled: true`) directly into `motionTimelineProvider` + `documentNodesProvider`.
   - **Drawing → Canvas Vectorization:** Simplify and fit `DrawingStroke`s into editable `NodeType.vectorPath` (`VectorPathPayload` with cubic `BezierPoint` handles) placed on the active Canvas page.
   - **Drawing → Decks / Atelier Assets:** Render transparent PNG artboard via `DrawingPaperRenderer`, save to `AssetLibrary` / `DocumentAssetManifest`, and insert as a clean `NodeType.image` into the active Deck/Atelier/Canvas frame.

## 2. Verification Plan
- Unit & widget tests for durable per-layer Liquify/Filter persistence + tile-diff undo, `DrawingPaperRenderer.buildRenderedRasterPreview` blend/clip/mask/adjustment compositing, `windows/CMakeLists.txt` DLL install contract, `BrushFormatImporter` real binary `.abr`/`.brushset`/`.kpp` decoding, 256-LUT Curves/GradientMap accuracy, persistent Timelapse MP4/WebM export via fake `VideoExportWorker`, and all 3 cross-studio bridges (`DrawingStudioBridgeService`).
- Must pass `dart format`, `flutter analyze --no-pub`, `dart compile js` Web check on `raster_asset_store.dart`, and all Drawing Studio + Canvas tests.
