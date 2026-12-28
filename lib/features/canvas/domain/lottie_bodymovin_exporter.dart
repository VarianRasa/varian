import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../../domain/models/vector_path_payload.dart';
import 'motion_clip_exporter.dart';
import 'motion_timeline_engine.dart';

/// Pure-Dart Bodymovin v5.7+ Lottie JSON exporter for Motion Studio timelines.
///
/// Supports:
/// - `ShapePayload` (`ty: 4` with `rc` / `el`, `fl`, `st`, corner radius)
/// - `VectorPathPayload` (`ty: 4` with `sh` cubic vertices `v/i/o/c` + optional `tm` trim path)
/// - `FramePayload` / solid fallback (`ty: 1`)
/// - `GroupPayload` parenting (`ty: 3` null layers + `ind` / `parent` links)
/// - `startTime` / `endTime` clip ranges mapped to `ip` / `op`
/// - Keyframed `ks` (`p`, `s` non-uniform `scaleX`/`scaleY`, `r`, `o`, `a` pivot, `sk` skew)
///   with per-segment bezier handles (`i:{x,y}`, `o:{x,y}`) and `h: 1` hold keyframes
///   for [MotionEasing.step].
class LottieBodymovinExporter {
  const LottieBodymovinExporter._();

  static const String bodymovinVersion = '5.7.14';

  /// Exports [baseNodes] and [timeline] as a Bodymovin v5.7+ JSON string.
  static String exportJson({
    required List<CanvasNode> baseNodes,
    required MotionTimelineState timeline,
    String compositionName = 'Varian Motion',
    int? width,
    int? height,
    int? fps,
    bool pretty = true,
  }) {
    final map = exportMap(
      baseNodes: baseNodes,
      timeline: timeline,
      compositionName: compositionName,
      width: width,
      height: height,
      fps: fps,
    );
    return pretty
        ? const JsonEncoder.withIndent('  ').convert(map)
        : jsonEncode(map);
  }

  /// Exports [baseNodes] and [timeline] as a Bodymovin v5.7+ JSON-ready map.
  static Map<String, dynamic> exportMap({
    required List<CanvasNode> baseNodes,
    required MotionTimelineState timeline,
    String compositionName = 'Varian Motion',
    int? width,
    int? height,
    int? fps,
  }) {
    final fr = (fps ?? timeline.fps).clamp(1, 120);
    final totalFrames = math.max(1, (timeline.durationSeconds * fr).round());

    final visibleNodes = baseNodes
        .where((node) => node.visible)
        .toList(growable: false);
    final sceneBounds = visibleNodes.isEmpty
        ? const Rect.fromLTWH(0, 0, 640, 360)
        : MotionClipExporter.computeAnimatedSceneBounds(
            visibleNodes,
            timeline,
            sampleSteps: 8,
          );

    final compW = (width ?? sceneBounds.width.ceil()).clamp(16, 8192);
    final compH = (height ?? sceneBounds.height.ceil()).clamp(16, 8192);
    final origin = Offset(
      sceneBounds.center.dx - compW * 0.5,
      sceneBounds.center.dy - compH * 0.5,
    );

    final parentMap = MotionTimelineEngine.resolveParentMap(visibleNodes);
    final nodeById = {for (final n in visibleNodes) n.id: n};

    // Lottie renders layers from bottom (last element) to top (index 0).
    final orderedTopToBottom = List<CanvasNode>.from(visibleNodes)
      ..sort((a, b) => b.zIndex.compareTo(a.zIndex));

    final indexById = <String, int>{};
    for (var i = 0; i < orderedTopToBottom.length; i++) {
      indexById[orderedTopToBottom[i].id] = i + 1;
    }

    final anySolo = timeline.hasAnySoloTrack;
    final layers = <Map<String, dynamic>>[];

    for (final node in orderedTopToBottom) {
      final ind = indexById[node.id]!;
      final parentId = parentMap[node.id];
      final parentNode = parentId != null ? nodeById[parentId] : null;
      final parentInd = parentId != null ? indexById[parentId] : null;

      final rawTrack = timeline.tracks[node.id];
      final activeTrack =
          rawTrack == null ||
              rawTrack.isEmpty ||
              rawTrack.muted ||
              (anySolo && !rawTrack.solo)
          ? null
          : rawTrack;

      final ip = activeTrack?.startTime != null
          ? _round3(activeTrack!.startTime! * fr)
          : 0;
      final rawOp = activeTrack?.endTime != null
          ? _round3(activeTrack!.endTime! * fr)
          : totalFrames;
      final op = rawOp <= ip ? _round3(ip + 1) : rawOp;

      final layer = _buildLayer(
        node: node,
        ind: ind,
        parentInd: parentInd,
        parentNode: parentNode,
        origin: origin,
        fr: fr,
        ip: ip,
        op: op,
        track: activeTrack,
      );
      layers.add(layer);
    }

    return <String, dynamic>{
      'v': bodymovinVersion,
      'fr': fr,
      'ip': 0,
      'op': totalFrames,
      'w': compW,
      'h': compH,
      'nm': compositionName,
      'ddd': 0,
      'assets': const <Map<String, dynamic>>[],
      'layers': layers,
    };
  }

  static Map<String, dynamic> _buildLayer({
    required CanvasNode node,
    required int ind,
    required int? parentInd,
    required CanvasNode? parentNode,
    required Offset origin,
    required int fr,
    required num ip,
    required num op,
    required NodeMotionTrack? track,
  }) {
    final payload = node.payload;
    final keyframes = track?.keyframes ?? const <MotionKeyframe>[];
    final layerName = _layerNameFor(node);

    final isSolidLayer = _isSolidLayer(node);
    final ks = _buildTransform(
      node: node,
      parentNode: parentNode,
      origin: origin,
      fr: fr,
      keyframes: keyframes,
      solidOriginAtTopLeft: isSolidLayer,
    );

    final base = <String, dynamic>{
      'ddd': 0,
      'ind': ind,
      'nm': layerName,
      'parent': ?parentInd,
      'sr': 1,
      'ks': ks,
      'ao': 0,
      'ip': ip,
      'op': op,
      'st': 0,
      'bm': 0,
    };

    if (node.type == NodeType.group || payload is GroupPayload) {
      return <String, dynamic>{...base, 'ty': 3};
    }

    if (payload is ShapePayload) {
      return <String, dynamic>{
        ...base,
        'ty': 4,
        'shapes': _buildShapePayloadItems(node, payload, keyframes, fr),
      };
    }

    if (payload is VectorPathPayload) {
      return <String, dynamic>{
        ...base,
        'ty': 4,
        'shapes': _buildVectorPathItems(node, payload, keyframes, fr),
      };
    }

    // FramePayload or solid fallback -> Bodymovin Solid Layer (ty: 1).
    final solidColor = payload is FramePayload
        ? payload.background
        : const Color(0xFF1E293B);
    return <String, dynamic>{
      ...base,
      'ty': 1,
      'sc': _hexRgb(solidColor),
      'sw': math.max(1, node.width.round()),
      'sh': math.max(1, node.height.round()),
    };
  }

  static bool _isSolidLayer(CanvasNode node) {
    final payload = node.payload;
    return node.type != NodeType.group &&
        payload is! GroupPayload &&
        payload is! ShapePayload &&
        payload is! VectorPathPayload;
  }

  static String _layerNameFor(CanvasNode node) {
    final explicit = node.name?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final payload = node.payload;
    if (payload is FramePayload && payload.name.trim().isNotEmpty) {
      return payload.name.trim();
    }
    if (payload is GroupPayload && payload.name.trim().isNotEmpty) {
      return payload.name.trim();
    }
    return '${node.type.name}_${node.id}';
  }

  static Map<String, dynamic> _buildTransform({
    required CanvasNode node,
    required CanvasNode? parentNode,
    required Offset origin,
    required int fr,
    required List<MotionKeyframe> keyframes,
    required bool solidOriginAtTopLeft,
  }) {
    final w = node.width;
    final h = node.height;
    final baseRotDeg = node.rotation * 180.0 / math.pi;

    // Parent local origin in world space:
    // - Solid layers (FramePayload / fallback) have anchor at (w/2, h/2) when
    //   centered, so local (0,0) is world (parent.x, parent.y).
    // - Shape/Vector/Group layers have anchor centered at (0,0), so local (0,0)
    //   is world (parent.bounds.center).
    final parentLocalOriginWorld = parentNode == null
        ? origin
        : (_isSolidLayer(parentNode)
              ? Offset(parentNode.x, parentNode.y)
              : parentNode.bounds.center);

    List<num> anchorFor(MotionKeyframe? kf) {
      final px = kf?.pivotX ?? 0.5;
      final py = kf?.pivotY ?? 0.5;
      if (solidOriginAtTopLeft) {
        return <num>[_round3(w * px), _round3(h * py), 0];
      }
      return <num>[_round3((px - 0.5) * w), _round3((py - 0.5) * h), 0];
    }

    List<num> positionFor(MotionKeyframe? kf) {
      final px = kf?.pivotX ?? 0.5;
      final py = kf?.pivotY ?? 0.5;
      final worldPivot = Offset(
        node.x + w * px + (kf?.dx ?? 0.0),
        node.y + h * py + (kf?.dy ?? 0.0),
      );
      final rel = worldPivot - parentLocalOriginWorld;
      return <num>[_round3(rel.dx), _round3(rel.dy), 0];
    }

    List<num> scaleFor(MotionKeyframe? kf) {
      final sx = (kf?.effectiveScaleX ?? 1.0) * 100.0;
      final sy = (kf?.effectiveScaleY ?? 1.0) * 100.0;
      return <num>[_round3(sx), _round3(sy), 100];
    }

    num rotationFor(MotionKeyframe? kf) =>
        _round3(baseRotDeg + (kf?.rotationDeg ?? 0.0));

    num opacityFor(MotionKeyframe? kf) => _round3(
      (node.opacity * (kf?.opacity ?? 1.0) * 100.0).clamp(0.0, 100.0),
    );

    num skewFor(MotionKeyframe? kf) => _round3(kf?.skewX ?? 0.0);

    return <String, dynamic>{
      'o': _scalarProp(
        keyframes: keyframes,
        fr: fr,
        staticValue: opacityFor(keyframes.isEmpty ? null : keyframes.first),
        valueOf: opacityFor,
      ),
      'r': _scalarProp(
        keyframes: keyframes,
        fr: fr,
        staticValue: rotationFor(keyframes.isEmpty ? null : keyframes.first),
        valueOf: rotationFor,
      ),
      'p': _vectorProp(
        keyframes: keyframes,
        fr: fr,
        staticValue: positionFor(keyframes.isEmpty ? null : keyframes.first),
        valueOf: positionFor,
      ),
      'a': _vectorProp(
        keyframes: keyframes,
        fr: fr,
        staticValue: anchorFor(keyframes.isEmpty ? null : keyframes.first),
        valueOf: anchorFor,
      ),
      's': _vectorProp(
        keyframes: keyframes,
        fr: fr,
        staticValue: scaleFor(keyframes.isEmpty ? null : keyframes.first),
        valueOf: scaleFor,
      ),
      'sk': _scalarProp(
        keyframes: keyframes,
        fr: fr,
        staticValue: skewFor(keyframes.isEmpty ? null : keyframes.first),
        valueOf: skewFor,
      ),
      'sa': const <String, dynamic>{'a': 0, 'k': 0},
    };
  }

  static List<Map<String, dynamic>> _buildShapePayloadItems(
    CanvasNode node,
    ShapePayload payload,
    List<MotionKeyframe> keyframes,
    int fr,
  ) {
    final items = <Map<String, dynamic>>[];
    final w = _round3(node.width);
    final h = _round3(node.height);

    if (node.type == NodeType.ellipse) {
      items.add(<String, dynamic>{
        'ty': 'el',
        'd': 1,
        'p': const <String, dynamic>{
          'a': 0,
          'k': [0, 0],
        },
        's': <String, dynamic>{
          'a': 0,
          'k': [w, h],
        },
        'nm': 'Ellipse',
      });
    } else {
      final hasAnimatedRadius = keyframes.any((k) => k.cornerRadius != null);
      final radiusProp = hasAnimatedRadius
          ? _scalarProp(
              keyframes: keyframes,
              fr: fr,
              staticValue: _round3(
                keyframes.first.cornerRadius ?? payload.cornerRadius,
              ),
              valueOf: (k) => _round3(k.cornerRadius ?? payload.cornerRadius),
            )
          : <String, dynamic>{'a': 0, 'k': _round3(payload.cornerRadius)};
      items.add(<String, dynamic>{
        'ty': 'rc',
        'd': 1,
        'p': const <String, dynamic>{
          'a': 0,
          'k': [0, 0],
        },
        's': <String, dynamic>{
          'a': 0,
          'k': [w, h],
        },
        'r': radiusProp,
        'nm': 'Rectangle',
      });
    }

    final fillAlpha = payload.fill.a * payload.fillOpacity;
    if (fillAlpha > 0.001 || keyframes.any((k) => k.fillColorArgb != null)) {
      final hasFillAnim = keyframes.any((k) => k.fillColorArgb != null);
      final fillColorProp = hasFillAnim
          ? _vectorProp(
              keyframes: keyframes,
              fr: fr,
              staticValue: _lottieColor(
                keyframes.first.fillColorArgb != null
                    ? Color(keyframes.first.fillColorArgb!)
                    : payload.fill,
              ),
              valueOf: (k) => _lottieColor(
                k.fillColorArgb != null
                    ? Color(k.fillColorArgb!)
                    : payload.fill,
              ),
            )
          : <String, dynamic>{'a': 0, 'k': _lottieColor(payload.fill)};
      items.add(<String, dynamic>{
        'ty': 'fl',
        'c': fillColorProp,
        'o': <String, dynamic>{
          'a': 0,
          'k': _round3((fillAlpha * 100.0).clamp(0.0, 100.0)),
        },
        'r': 1,
        'bm': 0,
        'nm': 'Fill',
      });
    }

    if (payload.strokeWidth > 0 &&
        (payload.stroke.a > 0.001 ||
            keyframes.any((k) => k.strokeColorArgb != null))) {
      final hasStrokeAnim = keyframes.any((k) => k.strokeColorArgb != null);
      final strokeColorProp = hasStrokeAnim
          ? _vectorProp(
              keyframes: keyframes,
              fr: fr,
              staticValue: _lottieColor(
                keyframes.first.strokeColorArgb != null
                    ? Color(keyframes.first.strokeColorArgb!)
                    : payload.stroke,
              ),
              valueOf: (k) => _lottieColor(
                k.strokeColorArgb != null
                    ? Color(k.strokeColorArgb!)
                    : payload.stroke,
              ),
            )
          : <String, dynamic>{'a': 0, 'k': _lottieColor(payload.stroke)};
      items.add(<String, dynamic>{
        'ty': 'st',
        'c': strokeColorProp,
        'o': <String, dynamic>{
          'a': 0,
          'k': _round3((payload.stroke.a * 100.0).clamp(0.0, 100.0)),
        },
        'w': <String, dynamic>{'a': 0, 'k': _round3(payload.strokeWidth)},
        'lc': 2,
        'lj': 2,
        'ml': 4,
        'bm': 0,
        'nm': 'Stroke',
      });
    }

    items.add(_identityShapeGroupTransform());
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'ty': 'gr',
        'nm': 'Shape Group',
        'np': items.length,
        'it': items,
      },
    ];
  }

  static List<Map<String, dynamic>> _buildVectorPathItems(
    CanvasNode node,
    VectorPathPayload payload,
    List<MotionKeyframe> keyframes,
    int fr,
  ) {
    final items = <Map<String, dynamic>>[];
    final halfW = node.width * 0.5;
    final halfH = node.height * 0.5;
    final subpaths = payload.allSubpaths;
    final closedFlags = payload.allSubpathClosed;

    for (var s = 0; s < subpaths.length; s++) {
      final pts = subpaths[s];
      if (pts.isEmpty) continue;
      final vertices = <List<num>>[];
      final inTangents = <List<num>>[];
      final outTangents = <List<num>>[];
      for (final bp in pts) {
        vertices.add(<num>[
          _round3(bp.point.dx - halfW),
          _round3(bp.point.dy - halfH),
        ]);
        inTangents.add(<num>[_round3(bp.handleIn.dx), _round3(bp.handleIn.dy)]);
        outTangents.add(<num>[
          _round3(bp.handleOut.dx),
          _round3(bp.handleOut.dy),
        ]);
      }
      items.add(<String, dynamic>{
        'ty': 'sh',
        'd': 1,
        'nm': 'Path ${s + 1}',
        'ks': <String, dynamic>{
          'a': 0,
          'k': <String, dynamic>{
            'c': s < closedFlags.length ? closedFlags[s] : payload.isClosed,
            'v': vertices,
            'i': inTangents,
            'o': outTangents,
          },
        },
      });
    }

    final hasTrim = keyframes.any(
      (k) => k.trimStart > 1e-4 || k.trimEnd < 1.0 - 1e-4,
    );
    if (hasTrim) {
      items.add(<String, dynamic>{
        'ty': 'tm',
        'nm': 'Trim Paths',
        'm': 1,
        's': _scalarProp(
          keyframes: keyframes,
          fr: fr,
          staticValue: _round3(keyframes.first.trimStart * 100.0),
          valueOf: (k) => _round3(k.trimStart * 100.0),
        ),
        'e': _scalarProp(
          keyframes: keyframes,
          fr: fr,
          staticValue: _round3(keyframes.first.trimEnd * 100.0),
          valueOf: (k) => _round3(k.trimEnd * 100.0),
        ),
        'o': const <String, dynamic>{'a': 0, 'k': 0},
      });
    }

    if (payload.fill.a > 0.001 ||
        keyframes.any((k) => k.fillColorArgb != null)) {
      final hasFillAnim = keyframes.any((k) => k.fillColorArgb != null);
      final fillColorProp = hasFillAnim
          ? _vectorProp(
              keyframes: keyframes,
              fr: fr,
              staticValue: _lottieColor(
                keyframes.first.fillColorArgb != null
                    ? Color(keyframes.first.fillColorArgb!)
                    : payload.fill,
              ),
              valueOf: (k) => _lottieColor(
                k.fillColorArgb != null
                    ? Color(k.fillColorArgb!)
                    : payload.fill,
              ),
            )
          : <String, dynamic>{'a': 0, 'k': _lottieColor(payload.fill)};
      items.add(<String, dynamic>{
        'ty': 'fl',
        'c': fillColorProp,
        'o': <String, dynamic>{
          'a': 0,
          'k': _round3((payload.fill.a * 100.0).clamp(0.0, 100.0)),
        },
        'r': payload.fillRule == VectorFillRule.evenOdd ? 2 : 1,
        'bm': 0,
        'nm': 'Fill',
      });
    }

    if (payload.strokeWidth > 0 &&
        (payload.stroke.a > 0.001 ||
            keyframes.any((k) => k.strokeColorArgb != null))) {
      final hasStrokeAnim = keyframes.any((k) => k.strokeColorArgb != null);
      final strokeColorProp = hasStrokeAnim
          ? _vectorProp(
              keyframes: keyframes,
              fr: fr,
              staticValue: _lottieColor(
                keyframes.first.strokeColorArgb != null
                    ? Color(keyframes.first.strokeColorArgb!)
                    : payload.stroke,
              ),
              valueOf: (k) => _lottieColor(
                k.strokeColorArgb != null
                    ? Color(k.strokeColorArgb!)
                    : payload.stroke,
              ),
            )
          : <String, dynamic>{'a': 0, 'k': _lottieColor(payload.stroke)};
      final lineCap = switch (payload.strokeCap) {
        VectorStrokeCap.butt => 1,
        VectorStrokeCap.round => 2,
        VectorStrokeCap.square => 3,
      };
      final lineJoin = switch (payload.strokeJoin) {
        VectorStrokeJoin.miter => 1,
        VectorStrokeJoin.round => 2,
        VectorStrokeJoin.bevel => 3,
      };
      items.add(<String, dynamic>{
        'ty': 'st',
        'c': strokeColorProp,
        'o': <String, dynamic>{
          'a': 0,
          'k': _round3((payload.stroke.a * 100.0).clamp(0.0, 100.0)),
        },
        'w': <String, dynamic>{'a': 0, 'k': _round3(payload.strokeWidth)},
        'lc': lineCap,
        'lj': lineJoin,
        'ml': 4,
        if (payload.dashPattern.isNotEmpty)
          'd': <Map<String, dynamic>>[
            for (var i = 0; i < payload.dashPattern.length; i++)
              <String, dynamic>{
                'n': i.isEven ? 'd' : 'g',
                'nm': i.isEven ? 'dash' : 'gap',
                'v': <String, dynamic>{
                  'a': 0,
                  'k': _round3(payload.dashPattern[i]),
                },
              },
            if (payload.dashOffset.abs() > 1e-4)
              <String, dynamic>{
                'n': 'o',
                'nm': 'offset',
                'v': <String, dynamic>{
                  'a': 0,
                  'k': _round3(payload.dashOffset),
                },
              },
          ],
        'bm': 0,
        'nm': 'Stroke',
      });
    }

    items.add(_identityShapeGroupTransform());
    return <Map<String, dynamic>>[
      <String, dynamic>{
        'ty': 'gr',
        'nm': 'Vector Group',
        'np': items.length,
        'it': items,
      },
    ];
  }

  static Map<String, dynamic> _identityShapeGroupTransform() =>
      const <String, dynamic>{
        'ty': 'tr',
        'p': {
          'a': 0,
          'k': [0, 0],
        },
        'a': {
          'a': 0,
          'k': [0, 0],
        },
        's': {
          'a': 0,
          'k': [100, 100],
        },
        'r': {'a': 0, 'k': 0},
        'o': {'a': 0, 'k': 100},
        'sk': {'a': 0, 'k': 0},
        'sa': {'a': 0, 'k': 0},
        'nm': 'Transform',
      };

  static Map<String, dynamic> _scalarProp({
    required List<MotionKeyframe> keyframes,
    required int fr,
    required num staticValue,
    required num Function(MotionKeyframe) valueOf,
  }) {
    if (keyframes.length < 2) {
      return <String, dynamic>{'a': 0, 'k': staticValue};
    }
    final values = keyframes.map(valueOf).toList(growable: false);
    final varies = values.any((v) => (v - values.first).abs() > 1e-4);
    if (!varies) {
      return <String, dynamic>{'a': 0, 'k': values.first};
    }
    final frames = <Map<String, dynamic>>[];
    for (var i = 0; i < keyframes.length; i++) {
      final t = _round3(keyframes[i].timeSeconds * fr);
      final isLast = i == keyframes.length - 1;
      if (isLast) {
        frames.add(<String, dynamic>{
          't': t,
          's': <num>[values[i]],
        });
      } else {
        final nextKf = keyframes[i + 1];
        final entry = <String, dynamic>{
          't': t,
          's': <num>[values[i]],
          'e': <num>[values[i + 1]],
        };
        if (nextKf.easing == MotionEasing.step) {
          entry['h'] = 1;
        } else {
          final curve = _bezierForKeyframe(nextKf);
          entry['o'] = <String, dynamic>{
            'x': <num>[_round3(curve.x1)],
            'y': <num>[_round3(curve.y1)],
          };
          entry['i'] = <String, dynamic>{
            'x': <num>[_round3(curve.x2)],
            'y': <num>[_round3(curve.y2)],
          };
        }
        frames.add(entry);
      }
    }
    return <String, dynamic>{'a': 1, 'k': frames};
  }

  static Map<String, dynamic> _vectorProp({
    required List<MotionKeyframe> keyframes,
    required int fr,
    required List<num> staticValue,
    required List<num> Function(MotionKeyframe) valueOf,
  }) {
    if (keyframes.length < 2) {
      return <String, dynamic>{'a': 0, 'k': staticValue};
    }
    final values = keyframes.map(valueOf).toList(growable: false);
    final varies = values.any((vec) => !_vecEquals(vec, values.first));
    if (!varies) {
      return <String, dynamic>{'a': 0, 'k': values.first};
    }
    final frames = <Map<String, dynamic>>[];
    for (var i = 0; i < keyframes.length; i++) {
      final t = _round3(keyframes[i].timeSeconds * fr);
      final isLast = i == keyframes.length - 1;
      if (isLast) {
        frames.add(<String, dynamic>{'t': t, 's': values[i]});
      } else {
        final nextKf = keyframes[i + 1];
        final entry = <String, dynamic>{
          't': t,
          's': values[i],
          'e': values[i + 1],
        };
        if (nextKf.easing == MotionEasing.step) {
          entry['h'] = 1;
        } else {
          final curve = _bezierForKeyframe(nextKf);
          final dims = values[i].length;
          entry['o'] = <String, dynamic>{
            'x': List<num>.filled(dims, _round3(curve.x1)),
            'y': List<num>.filled(dims, _round3(curve.y1)),
          };
          entry['i'] = <String, dynamic>{
            'x': List<num>.filled(dims, _round3(curve.x2)),
            'y': List<num>.filled(dims, _round3(curve.y2)),
          };
        }
        frames.add(entry);
      }
    }
    return <String, dynamic>{'a': 1, 'k': frames};
  }

  static MotionCubicBezier _bezierForKeyframe(MotionKeyframe kf) {
    return switch (kf.easing) {
      MotionEasing.cubicBezier => kf.cubicBezier ?? MotionCubicBezier.easeInOut,
      MotionEasing.linear => MotionCubicBezier.linear,
      MotionEasing.easeIn => MotionCubicBezier.easeIn,
      MotionEasing.easeOut => MotionCubicBezier.easeOut,
      MotionEasing.easeInOut => MotionCubicBezier.easeInOut,
      MotionEasing.spring => MotionCubicBezier.snappy,
      MotionEasing.bounce => const MotionCubicBezier(0.34, 1.56, 0.64, 1.0),
      MotionEasing.step => MotionCubicBezier.linear,
    };
  }

  static bool _vecEquals(List<num> a, List<num> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 1e-4) return false;
    }
    return true;
  }

  static List<num> _lottieColor(Color c) => <num>[
    _round3(c.r),
    _round3(c.g),
    _round3(c.b),
    1,
  ];

  static String _hexRgb(Color c) {
    final rgb = c.toARGB32() & 0xFFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0')}';
  }

  static double _round3(double value) => double.parse(value.toStringAsFixed(3));
}
