# Wave 3 — Motion Studio Pro Design

**Date:** 2026-12-28
**Program:** Varian 6-Studio Maturity Roadmap ([2026-12-28-studio-maturity-roadmap.md](2026-12-28-studio-maturity-roadmap.md))
**Depends On:** Wave 0 (`VideoExportWorker`, `StudioHostDelegate`, Document CRDT), Wave 2 (`DrawingStudioBridgeService`)
**Target Platforms:** Web + Windows Desktop Parity + Supabase Backend

---

## 1. Goals & Scope

Transform `WorkspaceStudioMode.motion` into a Jitter/Rive/After Effects/Framer Motion-grade animation studio with zero timeline UX bugs, deep keyframing + Graph Editor, synced audio/video lanes, Lottie JSON + multi-keyframe codegen, and live bridges to Decks, Prototyping, and AI Video:

1. **Timeline UX Fixes & Keyframe Tooling:**
   - Synchronize horizontal scrolling between `_buildRulerRow` and `_buildLayerTrackRow` inside `MotionTimelineDockStrip` via a shared `ScrollController` (`SizedBox(width: trackContentWidth)`) so `timelineZoom > 1.0` scrolls cleanly without overflow/clipping, adjusting scrub hit-testing for scroll offset.
   - Add `beginGestureEdit()` / `commitGestureEdit()` (or `recordUndo: false` during drag update) on `MotionTimelineNotifier` so dragging keyframe diamonds and In/Out clip trim handles records 1 undo step instead of flooding the 60-step stack.
   - Wire Copy/Paste keyframe controls + `Cmd/Ctrl+C`/`V` shortcuts and onion-skin frame count stepper (`1..5`) into `MotionTimelineDockStrip` and `CanvasEditorSurface`.
2. **Per-Property Tracks, Multi-Select & Cubic-Bezier / Spring Graph Editor:**
   - Extend `MotionKeyframe` backward-compatibly with `scaleX`, `scaleY`, `skewX`, `skewY`, `pivotX`, `pivotY`, `fillColorArgb`, `strokeColorArgb`, `cornerRadius`, `blurSigma`, `trimStart`, `trimEnd`, plus custom `MotionCubicBezier(x1, y1, x2, y2)` and `MotionSpringParams(mass, stiffness, damping)` evaluators.
   - Generalize `_MotionTransform2D` and `MotionTimelineEngine.evaluateNodes` to support non-uniform scale, skew, pivot, color/radius/blur interpolation, and vector `trimStart`/`trimEnd` path trimming.
   - Add multi-keyframe selection (`selectedKeyframes`), `staggerSelectedKeyframes` / `offsetSelectedKeyframes`, expandable per-property sub-tracks, and an interactive **Graph Editor** (`CustomPaint` curve with draggable `P1`/`P2` cubic-bezier handles + spring physics sliders) inside `MotionTimelineDockStrip`.
3. **Audio Waveform Lane & Synced `videoCard` / `audioCard` Playback + Export Mux:**
   - Add `MotionAudioTrack` (linked `nodeId`/artifact ref, offset, trim, volume, `waveformSamples`, `beatMarkers`) to `MotionTimelineState` and render a pinned waveform + beat-marker lane in `MotionTimelineDockStrip`.
   - Sync `InlineAudioCardWidget` and `InlineVideoCardWidget` with `motionTimelineProvider` (`externalPlayheadSeconds`, `externalPlaying`) during Motion scrubbing/playback, and pass resolved active audio track bytes into Wave 0's `MotionClipExporter.exportVideo` (`VideoExportWorker` audio mux).
4. **Lottie (Bodymovin v5.7+) Export & Multi-Keyframe Codegen:**
   - Implement pure-Dart `LottieBodymovinExporter` (`MotionExportFormat.lottieJson`) emitting valid Bodymovin JSON (`v: "5.7.14"`, `fr`, `ip`, `op`, `w`, `h`, `layers` for shapes, vector paths with trim `tm`, solids/frames, parent hierarchy, `ks` keyframed transforms with per-segment bezier handles `i`/`o` & `h:1` hold/step).
   - Upgrade `DevRecursiveCodegen.generateMotionCode` so ALL 5 targets (CSS per-stop timing-function, Framer Motion arrays + `times` + `ease[]`, GSAP `gsap.timeline()`, Flutter `TweenSequence`, SwiftUI `KeyframeAnimator`) emit every keyframe and per-segment easing/bezier/spring (fixing the `.first`/`.last` truncation).
5. **Cross-Studio Bridges:**
   - **Rive-style State Ranges (`MotionStateRange`):** Add named timeline state ranges on `MotionTimelineState` and bind `PrototypeAction.setState` / `playMotionState` in `PresentationScreen` so interactive prototype triggers play targeted motion ranges smoothly.
   - **Decks Live Slide Motion:** Pass `motionTimeline` into `DeckPresentOverlay` with a per-slide `Ticker` (honoring `MediaQuery.disableAnimationsOf`) so slides animate live during presentations.
   - **AI Video → Motion Track:** Auto-register / add "Send to Motion Track" for AI-generated `videoCard` clips (setting `startTime`/`endTime` at playhead and expanding timeline duration if needed).

## 2. Verification Plan
- Unit & widget tests for synced zoom scrolling, single-step drag undo, copy/paste & onion-skin UI, extended per-property evaluation + cubic-bezier/spring math + Graph Editor widget, audio waveform lane + beat markers, Lottie v5.7 JSON schema validation, multi-keyframe codegen across all 5 targets, `MotionStateRange` playback, and Decks live slide motion.
- Must pass `dart format`, `flutter analyze --no-pub`, and all Motion + Dev Studio + Decks + Presentation tests.
