import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';

import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/node.dart';
import '../../../domain/models/node_payload.dart';
import '../../canvas/domain/motion_timeline_engine.dart';
import '../../canvas/state/workspace_studio_provider.dart';
import 'dev_layout_ir.dart';
import 'dev_studio_models.dart';

/// Animation target library for motion codegen inside Dev Studio.
enum DevMotionTarget {
  css('CSS Keyframes', 'css'),
  framerMotion('Framer Motion', 'tsx'),
  gsap('GSAP Timeline', 'ts'),
  flutterAnimate('Flutter Animation', 'dart'),
  swiftUi('SwiftUI Animation', 'swift');

  final String label;
  final String languageId;

  const DevMotionTarget(this.label, this.languageId);
}

/// Multi-file output bundle produced from a Dev Studio selection.
@immutable
class DevCodeBundle {
  final String entryFileName;
  final Map<String, String> files;

  const DevCodeBundle({required this.entryFileName, required this.files});

  /// Encodes all files into a downloadable ZIP archive.
  Uint8List toZipBytes() {
    final archive = Archive();
    for (final entry in files.entries) {
      final data = utf8.encode(entry.value);
      archive.addFile(ArchiveFile(entry.key, data.length, data));
    }
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}

/// Production recursive multi-framework code generator driven by [DevIrNode].
abstract final class DevRecursiveCodegen {
  /// Generates framework-idiomatic recursive source code for [ir].
  static String generate(
    WorkspaceDevFramework framework,
    DevIrNode ir, {
    DevCodegenOptions options = const DevCodegenOptions(),
    Map<String, dynamic>? mockData,
  }) {
    final compName = _cleanComponentName(ir.identifier, framework);
    return switch (framework) {
      WorkspaceDevFramework.flutter => _emitFlutter(
        ir,
        compName,
        options: options,
        mockData: mockData,
      ),
      WorkspaceDevFramework.react => _emitReact(
        ir,
        compName,
        options: options,
        isNext: false,
        mockData: mockData,
      ),
      WorkspaceDevFramework.nextjs => _emitReact(
        ir,
        compName,
        options: options,
        isNext: true,
        mockData: mockData,
      ),
      WorkspaceDevFramework.tailwind => _emitTailwindHtml(ir, options: options),
      WorkspaceDevFramework.htmlCss => _emitHtmlCss(ir, options: options),
      WorkspaceDevFramework.vue => _emitVue(
        ir,
        compName,
        options: options,
        mockData: mockData,
      ),
      WorkspaceDevFramework.swiftui => _emitSwiftUi(
        ir,
        compName,
        options: options,
        mockData: mockData,
      ),
      WorkspaceDevFramework.compose => _emitCompose(
        ir,
        compName,
        options: options,
        mockData: mockData,
      ),
      WorkspaceDevFramework.svelte => _emitSvelte(
        ir,
        compName,
        options: options,
        mockData: mockData,
      ),
      WorkspaceDevFramework.reactNative => _emitReactNative(
        ir,
        compName,
        options: options,
        mockData: mockData,
      ),
    };
  }

  /// Generates a multi-file code bundle (component + tokens + types + SPEC.md).
  static DevCodeBundle generateBundle({
    required WorkspaceDevFramework framework,
    required DevIrNode ir,
    required String tokensOutput,
    required String tokensFileName,
    DevCodegenOptions options = const DevCodegenOptions(),
    Map<String, dynamic>? mockData,
    List<DevSpecAnnotation> annotations = const [],
  }) {
    final stem = DevLayoutIrBuilder.snakeIdentifier(ir.name);
    final pascal = DevLayoutIrBuilder.pascalIdentifier(ir.name);
    final mainCode = generate(
      framework,
      ir,
      options: options,
      mockData: mockData,
    );
    final entryName = switch (framework) {
      WorkspaceDevFramework.flutter => 'lib/widgets/$stem.dart',
      WorkspaceDevFramework.react => 'src/components/$pascal.tsx',
      WorkspaceDevFramework.nextjs => 'app/components/$pascal.tsx',
      WorkspaceDevFramework.tailwind => '$stem.html',
      WorkspaceDevFramework.htmlCss => 'index.html',
      WorkspaceDevFramework.vue => 'src/components/$pascal.vue',
      WorkspaceDevFramework.swiftui => 'Sources/Views/${pascal}View.swift',
      WorkspaceDevFramework.compose => 'app/src/main/java/ui/$pascal.kt',
      WorkspaceDevFramework.svelte => 'src/lib/components/$pascal.svelte',
      WorkspaceDevFramework.reactNative => 'src/components/$pascal.tsx',
    };

    final files = <String, String>{
      entryName: mainCode,
      tokensFileName: tokensOutput,
      'SPEC.md': generateSpecMarkdown(
        ir: ir,
        framework: framework,
        options: options,
        annotations: annotations,
        mockData: mockData,
      ),
    };

    if (mockData != null && mockData.isNotEmpty) {
      files['models/$stem.types.ts'] = _generateTypeScriptModel(
        '${pascal}Data',
        mockData,
      );
      files['models/${stem}_model.dart'] = _generateDartModel(
        '${pascal}Data',
        mockData,
      );
    }

    return DevCodeBundle(entryFileName: entryName, files: files);
  }

  /// Generates a standalone, self-contained HTML preview document for Live Preview.
  static String generateLivePreviewHtml(
    DevIrNode ir, {
    DesignTokenSet? tokenSet,
    bool darkBackground = true,
    bool rtl = false,
    double textScale = 1.0,
  }) {
    final cssRules = StringBuffer();
    final bodyHtml = StringBuffer();
    var counter = 0;

    void walk(DevIrNode node, {required bool isAbsoluteChild}) {
      final cls = 'v-n-${counter++}';
      final w = node.width.round();
      final h = node.height.round();
      cssRules.writeln('.$cls {');
      cssRules.writeln('  box-sizing: border-box;');
      if (isAbsoluteChild) {
        cssRules.writeln('  position: absolute;');
        cssRules.writeln('  left: ${node.localX.round()}px;');
        cssRules.writeln('  top: ${node.localY.round()}px;');
      } else {
        cssRules.writeln('  position: relative;');
      }
      cssRules.writeln('  width: ${w}px;');
      cssRules.writeln('  min-height: ${h}px;');
      if (node.opacity < 0.999) {
        cssRules.writeln('  opacity: ${node.opacity.toStringAsFixed(2)};');
      }
      if (node.rotationDeg.abs() > 0.1) {
        cssRules.writeln(
          '  transform: rotate(${node.rotationDeg.toStringAsFixed(1)}deg);',
        );
      }
      if (node.backgroundColor != null) {
        if (node.gradientEndColor != null) {
          cssRules.writeln(
            '  background: linear-gradient(135deg, ${DevLayoutIrBuilder.hexColor(node.backgroundColor!)}, ${DevLayoutIrBuilder.hexColor(node.gradientEndColor!)});',
          );
        } else {
          cssRules.writeln(
            '  background-color: ${DevLayoutIrBuilder.hexColor(node.backgroundColor!)};',
          );
        }
      }
      if (node.borderColor != null && node.borderWidth > 0) {
        cssRules.writeln(
          '  border: ${node.borderWidth.toStringAsFixed(1)}px ${node.isDashedBorder ? 'dashed' : 'solid'} ${DevLayoutIrBuilder.hexColor(node.borderColor!)};',
        );
      }
      if (node.cornerRadius > 0) {
        cssRules.writeln('  border-radius: ${node.cornerRadius.round()}px;');
      }
      if (!node.padding.isZero) {
        cssRules.writeln(
          '  padding: ${node.padding.top.round()}px ${node.padding.right.round()}px ${node.padding.bottom.round()}px ${node.padding.left.round()}px;',
        );
      }
      if (node.shadow != null) {
        final s = node.shadow!;
        cssRules.writeln(
          '  box-shadow: ${s.offsetX.round()}px ${s.offsetY.round()}px ${s.blurRadius.round()}px ${DevLayoutIrBuilder.hexColor(s.color)};',
        );
      }
      if (node.layoutMode == DevIrLayoutMode.row ||
          node.layoutMode == DevIrLayoutMode.column) {
        cssRules.writeln('  display: flex;');
        cssRules.writeln(
          '  flex-direction: ${node.layoutMode == DevIrLayoutMode.row ? 'row' : 'column'};',
        );
        if (node.gap > 0) {
          cssRules.writeln('  gap: ${node.gap.round()}px;');
        }
      }
      if (node.typography != null) {
        final t = node.typography!;
        cssRules.writeln('  color: ${DevLayoutIrBuilder.hexColor(t.color)};');
        cssRules.writeln(
          '  font-size: ${(t.fontSize * textScale).toStringAsFixed(1)}px;',
        );
        cssRules.writeln('  font-weight: ${t.fontWeight.value};');
        cssRules.writeln('  line-height: ${t.lineHeight.toStringAsFixed(2)};');
        if (t.letterSpacing != 0) {
          cssRules.writeln(
            '  letter-spacing: ${t.letterSpacing.toStringAsFixed(2)}px;',
          );
        }
      }
      cssRules.writeln('}');

      final tag = node.semanticTag == 'img' ? 'div' : node.semanticTag;
      bodyHtml.write('<$tag class="$cls">');
      if (node.children.isNotEmpty) {
        for (final child in node.children) {
          walk(
            child,
            isAbsoluteChild: node.layoutMode == DevIrLayoutMode.stack,
          );
        }
      } else if (node.text != null && node.text!.isNotEmpty) {
        bodyHtml.write(_escapeHtml(node.text!));
      }
      bodyHtml.write('</$tag>');
    }

    walk(ir, isAbsoluteChild: false);

    final tokenVars = StringBuffer();
    if (tokenSet != null && tokenSet.entries.isNotEmpty) {
      tokenVars.writeln(':root {');
      for (final token in tokenSet.entries.values) {
        tokenVars.writeln(
          '  ${DevLayoutIrBuilder.cssVarName(token.name)}: ${token.cssValue(tokenSet.activeMode)};',
        );
      }
      tokenVars.writeln('}');
    }

    final pageBg = darkBackground ? '#0B1120' : '#F8FAFC';
    return '''<!doctype html>
<html lang="en" dir="${rtl ? 'rtl' : 'ltr'}">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>${_escapeHtml(ir.name)} Preview</title>
  <style>
    $tokenVars
    body {
      margin: 0;
      min-height: 100vh;
      display: grid;
      place-items: center;
      background: $pageBg;
      font-family: Inter, system-ui, -apple-system, sans-serif;
    }
    $cssRules
  </style>
</head>
<body>
  $bodyHtml
</body>
</html>''';
  }

  /// Generates animation/interaction code for [ir] targeting [target].
  static String generateMotionCode(DevIrNode ir, DevMotionTarget target) {
    final keyframes = ir.motionKeyframes;
    final interactions = ir.interactions;
    final name = DevLayoutIrBuilder.pascalIdentifier(ir.name);
    final slug = DevLayoutIrBuilder.snakeIdentifier(ir.name);
    final durationSec = keyframes.length >= 2
        ? math.max(
            0.15,
            keyframes.last.timeSeconds - keyframes.first.timeSeconds,
          )
        : (interactions.isNotEmpty
              ? interactions.first.durationMs / 1000.0
              : 0.24);
    final durationMs = (durationSec * 1000).round();
    final primaryKf = keyframes.length >= 2 ? keyframes.last : null;
    final easing = primaryKf?.easing ?? MotionEasing.easeOut;

    switch (target) {
      case DevMotionTarget.css:
        final buf = StringBuffer()
          ..writeln(
            '/* Motion spec for ${ir.name} ($durationMs ms, ${easing.label}) */',
          )
          ..writeln('@keyframes $slug-motion {');
        if (keyframes.isEmpty) {
          buf
            ..writeln(
              '  from { opacity: 0; transform: translateY(8px) scale(0.98); }',
            )
            ..writeln(
              '  to { opacity: 1; transform: translateY(0) scale(1); }',
            );
        } else {
          final start = keyframes.first.timeSeconds;
          final span = math.max(0.01, keyframes.last.timeSeconds - start);
          for (var i = 0; i < keyframes.length; i++) {
            final kf = keyframes[i];
            final pct = keyframes.length == 1
                ? 100
                : (((kf.timeSeconds - start) / span) * 100).round();
            final transforms = <String>[
              'translate(${kf.dx.round()}px, ${kf.dy.round()}px)',
              if (kf.scaleX != null ||
                  kf.scaleY != null ||
                  (kf.effectiveScaleX - kf.effectiveScaleY).abs() > 1e-3)
                'scaleX(${kf.effectiveScaleX.toStringAsFixed(2)}) scaleY(${kf.effectiveScaleY.toStringAsFixed(2)})'
              else
                'scale(${kf.scale.toStringAsFixed(2)})',
              if (kf.skewX.abs() > 1e-3)
                'skewX(${kf.skewX.toStringAsFixed(1)}deg)',
              if (kf.skewY.abs() > 1e-3)
                'skewY(${kf.skewY.toStringAsFixed(1)}deg)',
              'rotate(${kf.rotationDeg.round()}deg)',
            ];
            final decls = <String>[
              'opacity: ${kf.opacity.toStringAsFixed(2)}',
              'transform: ${transforms.join(' ')}',
              if (kf.blurSigma != null && kf.blurSigma! > 0.01)
                'filter: blur(${kf.blurSigma!.toStringAsFixed(1)}px)',
              if (kf.cornerRadius != null)
                'border-radius: ${kf.cornerRadius!.toStringAsFixed(1)}px',
              if (i < keyframes.length - 1)
                'animation-timing-function: ${_cssEasingForKeyframe(keyframes[i + 1])}',
            ];
            buf.writeln('  $pct% { ${decls.join('; ')}; }');
          }
        }
        buf
          ..writeln('}')
          ..writeln('.$slug {')
          ..writeln(
            '  animation: $slug-motion ${durationMs}ms ${primaryKf != null ? _cssEasingForKeyframe(primaryKf) : _cssEasing(easing)} both;',
          )
          ..writeln('}')
          ..writeln('@media (prefers-reduced-motion: reduce) {')
          ..writeln('  .$slug { animation: none; transition: none; }')
          ..writeln('}');
        return buf.toString();

      case DevMotionTarget.framerMotion:
        if (keyframes.length < 2) {
          final initial = keyframes.isNotEmpty ? keyframes.first : null;
          return '''import { motion } from 'framer-motion';

export function Animated$name({ children }: { children: React.ReactNode }) {
  return (
    <motion.div
      initial={{ opacity: ${initial?.opacity.toStringAsFixed(2) ?? '0'}, x: ${initial?.dx.round() ?? 0}, y: ${initial?.dy.round() ?? 8}, scaleX: ${initial?.effectiveScaleX.toStringAsFixed(2) ?? '0.98'}, scaleY: ${initial?.effectiveScaleY.toStringAsFixed(2) ?? '0.98'}, rotate: ${initial?.rotationDeg.round() ?? 0} }}
      animate={{ opacity: 1, x: 0, y: 0, scaleX: 1, scaleY: 1, rotate: 0 }}
      transition={{ duration: ${durationSec.toStringAsFixed(2)}, ease: '${_framerEase(easing)}' }}
    >
      {children}
    </motion.div>
  );
}''';
        }
        final start = keyframes.first.timeSeconds;
        final span = math.max(0.01, keyframes.last.timeSeconds - start);
        final times = [
          for (final kf in keyframes)
            ((kf.timeSeconds - start) / span)
                .clamp(0.0, 1.0)
                .toStringAsFixed(3),
        ].join(', ');
        final xs = keyframes.map((k) => k.dx.round()).join(', ');
        final ys = keyframes.map((k) => k.dy.round()).join(', ');
        final scaleXs = keyframes
            .map((k) => k.effectiveScaleX.toStringAsFixed(2))
            .join(', ');
        final scaleYs = keyframes
            .map((k) => k.effectiveScaleY.toStringAsFixed(2))
            .join(', ');
        final rotates = keyframes.map((k) => k.rotationDeg.round()).join(', ');
        final opacities = keyframes
            .map((k) => k.opacity.toStringAsFixed(2))
            .join(', ');
        final hasSkewX = keyframes.any((k) => k.skewX.abs() > 1e-3);
        final skewXs = keyframes
            .map((k) => k.skewX.toStringAsFixed(1))
            .join(', ');
        final hasBlur = keyframes.any((k) => (k.blurSigma ?? 0.0) > 0.01);
        final filters = keyframes
            .map((k) => "'blur(${(k.blurSigma ?? 0.0).toStringAsFixed(1)}px)'")
            .join(', ');
        final segmentEases = [
          for (var i = 1; i < keyframes.length; i++)
            _framerSegmentEase(keyframes[i]),
        ];
        final isSingleSpring =
            keyframes.length == 2 &&
            keyframes.last.easing == MotionEasing.spring;
        final springParams =
            keyframes.last.springParams ?? MotionSpringParams.standard;
        final transitionBlock = isSingleSpring
            ? "type: 'spring', mass: ${springParams.mass.toStringAsFixed(2)}, stiffness: ${springParams.stiffness.toStringAsFixed(1)}, damping: ${springParams.damping.toStringAsFixed(2)}, times: [$times]"
            : 'duration: ${durationSec.toStringAsFixed(2)}, times: [$times], ease: [${segmentEases.join(', ')}]';
        final animateFields = <String>[
          'x: [$xs]',
          'y: [$ys]',
          'scaleX: [$scaleXs]',
          'scaleY: [$scaleYs]',
          if (hasSkewX) 'skewX: [$skewXs]',
          'rotate: [$rotates]',
          'opacity: [$opacities]',
          if (hasBlur) 'filter: [$filters]',
        ].join(', ');
        final first = keyframes.first;
        return '''import { motion } from 'framer-motion';

export function Animated$name({ children }: { children: React.ReactNode }) {
  return (
    <motion.div
      initial={{ x: ${first.dx.round()}, y: ${first.dy.round()}, scaleX: ${first.effectiveScaleX.toStringAsFixed(2)}, scaleY: ${first.effectiveScaleY.toStringAsFixed(2)}, rotate: ${first.rotationDeg.round()}, opacity: ${first.opacity.toStringAsFixed(2)} }}
      animate={{ $animateFields }}
      transition={{ $transitionBlock }}
    >
      {children}
    </motion.div>
  );
}''';

      case DevMotionTarget.gsap:
        if (keyframes.length < 2) {
          final targetKf = keyframes.isNotEmpty ? keyframes.first : null;
          return '''import gsap from 'gsap';

export function play${name}Motion(target: gsap.TweenTarget) {
  const tl = gsap.timeline();
  tl.to(target, {
    duration: ${durationSec.toStringAsFixed(2)},
    x: ${targetKf?.dx.round() ?? 0},
    y: ${targetKf?.dy.round() ?? 0},
    scaleX: ${targetKf?.effectiveScaleX.toStringAsFixed(2) ?? '1.00'},
    scaleY: ${targetKf?.effectiveScaleY.toStringAsFixed(2) ?? '1.00'},
    rotation: ${targetKf?.rotationDeg.round() ?? 0},
    opacity: ${targetKf?.opacity.toStringAsFixed(2) ?? '1.00'},
    ease: '${_gsapEase(easing)}',
  });
  return tl;
}''';
        }
        final first = keyframes.first;
        final gsapBuf = StringBuffer()
          ..writeln("import gsap from 'gsap';")
          ..writeln('')
          ..writeln(
            'export function play${name}Motion(target: gsap.TweenTarget) {',
          )
          ..writeln('  const tl = gsap.timeline();')
          ..writeln('  tl.set(target, {')
          ..writeln('    x: ${first.dx.round()},')
          ..writeln('    y: ${first.dy.round()},')
          ..writeln('    scaleX: ${first.effectiveScaleX.toStringAsFixed(2)},')
          ..writeln('    scaleY: ${first.effectiveScaleY.toStringAsFixed(2)},')
          ..writeln(
            first.skewX.abs() > 1e-3
                ? '    skewX: ${first.skewX.toStringAsFixed(1)},'
                : '',
          )
          ..writeln('    rotation: ${first.rotationDeg.round()},')
          ..writeln('    opacity: ${first.opacity.toStringAsFixed(2)},')
          ..writeln('  });');
        for (var i = 1; i < keyframes.length; i++) {
          final prev = keyframes[i - 1];
          final curr = keyframes[i];
          final segDur = math.max(0.01, curr.timeSeconds - prev.timeSeconds);
          gsapBuf
            ..writeln('  tl.to(target, {')
            ..writeln('    duration: ${segDur.toStringAsFixed(3)},')
            ..writeln('    x: ${curr.dx.round()},')
            ..writeln('    y: ${curr.dy.round()},')
            ..writeln('    scaleX: ${curr.effectiveScaleX.toStringAsFixed(2)},')
            ..writeln(
              '    scaleY: ${curr.effectiveScaleY.toStringAsFixed(2)},',
            );
          if (curr.skewX.abs() > 1e-3 || prev.skewX.abs() > 1e-3) {
            gsapBuf.writeln('    skewX: ${curr.skewX.toStringAsFixed(1)},');
          }
          if (curr.blurSigma != null || prev.blurSigma != null) {
            gsapBuf.writeln(
              "    filter: 'blur(${(curr.blurSigma ?? 0.0).toStringAsFixed(1)}px)',",
            );
          }
          gsapBuf
            ..writeln('    rotation: ${curr.rotationDeg.round()},')
            ..writeln('    opacity: ${curr.opacity.toStringAsFixed(2)},')
            ..writeln("    ease: '${_gsapEaseForKeyframe(curr)}',")
            ..writeln('  });');
        }
        gsapBuf
          ..writeln('  return tl;')
          ..writeln('}');
        return gsapBuf.toString().replaceAll(
          '\n\n    rotation:',
          '\n    rotation:',
        );

      case DevMotionTarget.flutterAnimate:
        if (keyframes.length < 2) {
          final targetKf = keyframes.isNotEmpty ? keyframes.first : null;
          return '''class Animated$name extends StatelessWidget {
  final bool active;
  final Widget child;

  const Animated$name({super.key, required this.active, required this.child});

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : const Duration(milliseconds: $durationMs);
    return AnimatedOpacity(
      duration: duration,
      curve: ${_flutterCurve(easing)},
      opacity: active ? ${targetKf?.opacity.toStringAsFixed(2) ?? '1.0'} : 0.0,
      child: AnimatedScale(
        duration: duration,
        curve: ${_flutterCurve(easing)},
        scale: active ? ${targetKf?.scale.toStringAsFixed(2) ?? '1.0'} : 0.96,
        child: child,
      ),
    );
  }
}''';
        }
        String buildSequence(
          String fieldName,
          double Function(MotionKeyframe) pick,
        ) {
          final items = StringBuffer();
          final span = math.max(
            0.01,
            keyframes.last.timeSeconds - keyframes.first.timeSeconds,
          );
          for (var i = 0; i < keyframes.length - 1; i++) {
            final a = keyframes[i];
            final b = keyframes[i + 1];
            final segWeight = math.max(
              0.01,
              ((b.timeSeconds - a.timeSeconds) / span) * 100.0,
            );
            items.writeln('''      TweenSequenceItem<double>(
        tween: Tween<double>(begin: ${pick(a).toStringAsFixed(3)}, end: ${pick(b).toStringAsFixed(3)})
            .chain(CurveTween(curve: ${_flutterCurveForKeyframe(b)})),
        weight: ${segWeight.toStringAsFixed(2)},
      ),''');
          }
          return '''    _$fieldName = TweenSequence<double>([
${items.toString().trimRight()}
    ]).animate(_controller);''';
        }
        final hasSkewX = keyframes.any((k) => k.skewX.abs() > 1e-3);
        return '''class Animated$name extends StatefulWidget {
  final bool active;
  final Widget child;

  const Animated$name({super.key, required this.active, required this.child});

  @override
  State<Animated$name> createState() => _Animated${name}State();
}

class _Animated${name}State extends State<Animated$name>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _dx;
  late final Animation<double> _dy;
  late final Animation<double> _scaleX;
  late final Animation<double> _scaleY;
  late final Animation<double> _rotationDeg;
  late final Animation<double> _opacity;${hasSkewX ? '\n  late final Animation<double> _skewX;' : ''}

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: $durationMs),
    );
${buildSequence('dx', (k) => k.dx)}
${buildSequence('dy', (k) => k.dy)}
${buildSequence('scaleX', (k) => k.effectiveScaleX)}
${buildSequence('scaleY', (k) => k.effectiveScaleY)}
${buildSequence('rotationDeg', (k) => k.rotationDeg)}
${buildSequence('opacity', (k) => k.opacity)}${hasSkewX ? '\n${buildSequence('skewX', (k) => k.skewX)}' : ''}
    if (widget.active) _controller.forward();
  }

  @override
  void didUpdateWidget(covariant Animated$name oldWidget) {
    super.didUpdateWidget(oldWidget);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _controller.duration = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: $durationMs);
    if (widget.active != oldWidget.active) {
      if (widget.active) {
        _controller.forward(from: 0.0);
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final matrix = Matrix4.identity()
          ..translate(_dx.value, _dy.value)
          ..rotateZ(_rotationDeg.value * 3.14159265 / 180.0)${hasSkewX ? '\n          ..setEntry(0, 1, math.tan(_skewX.value * 3.14159265 / 180.0))' : ''}
          ..scale(_scaleX.value, _scaleY.value, 1.0);
        return Opacity(
          opacity: _opacity.value.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: matrix,
            child: child,
          ),
        );
      },
    );
  }
}''';

      case DevMotionTarget.swiftUi:
        if (keyframes.length < 2) {
          final targetKf = keyframes.isNotEmpty ? keyframes.first : null;
          return '''struct Animated${name}Modifier: ViewModifier {
  let isActive: Bool

  func body(content: Content) -> some View {
    content
      .opacity(isActive ? ${targetKf?.opacity.toStringAsFixed(2) ?? '1.0'} : 0.0)
      .scaleEffect(isActive ? ${targetKf?.scale.toStringAsFixed(2) ?? '1.0'} : 0.96)
      .offset(x: isActive ? ${targetKf?.dx.round() ?? 0} : 0, y: isActive ? ${targetKf?.dy.round() ?? 0} : 8)
      .animation(${_swiftAnimation(easing, durationSec)}, value: isActive)
  }
}''';
        }
        String buildTrack(
          String keyPath,
          double Function(MotionKeyframe) pick,
        ) {
          final lines = StringBuffer()
            ..writeln('        KeyframeTrack(\\.$keyPath) {');
          for (var i = 1; i < keyframes.length; i++) {
            final prev = keyframes[i - 1];
            final curr = keyframes[i];
            final segDur = math.max(0.01, curr.timeSeconds - prev.timeSeconds);
            lines.writeln(
              '          ${_swiftKeyframeExpr(curr, pick(curr), segDur)}',
            );
          }
          lines.write('        }');
          return lines.toString();
        }
        final first = keyframes.first;
        return '''import SwiftUI

struct ${name}AnimationValues {
  var dx: Double = ${first.dx.toStringAsFixed(2)}
  var dy: Double = ${first.dy.toStringAsFixed(2)}
  var scaleX: Double = ${first.effectiveScaleX.toStringAsFixed(3)}
  var scaleY: Double = ${first.effectiveScaleY.toStringAsFixed(3)}
  var rotationDeg: Double = ${first.rotationDeg.toStringAsFixed(2)}
  var opacity: Double = ${first.opacity.toStringAsFixed(3)}
}

struct Animated${name}Modifier: ViewModifier {
  let isActive: Bool

  func body(content: Content) -> some View {
    KeyframeAnimator(
      initialValue: ${name}AnimationValues(),
      trigger: isActive
    ) { value in
      content
        .opacity(value.opacity)
        .scaleEffect(x: value.scaleX, y: value.scaleY)
        .rotationEffect(.degrees(value.rotationDeg))
        .offset(x: value.dx, y: value.dy)
    } keyframes: { _ in
${buildTrack('dx', (k) => k.dx)}
${buildTrack('dy', (k) => k.dy)}
${buildTrack('scaleX', (k) => k.effectiveScaleX)}
${buildTrack('scaleY', (k) => k.effectiveScaleY)}
${buildTrack('rotationDeg', (k) => k.rotationDeg)}
${buildTrack('opacity', (k) => k.opacity)}
    }
  }
}''';
    }
  }

  /// Generates a routing scaffold from all prototype navigation flows on the page.
  static String generateRouteScaffold(
    WorkspaceDevFramework framework,
    List<CanvasNode> nodes,
  ) {
    final frames = [
      for (final n in nodes)
        if (n.type == NodeType.frame && n.visible) n,
    ];
    if (frames.isEmpty) {
      return '// Add at least one Frame on the canvas to generate routes.';
    }
    final routes = [
      for (final f in frames)
        (
          name: DevLayoutIrBuilder.pascalIdentifier(
            f.name ?? (f.payload as FramePayload).name,
          ),
          slug: DevLayoutIrBuilder.snakeIdentifier(
            f.name ?? (f.payload as FramePayload).name,
          ).replaceAll('_', '-'),
          interactions: f.prototypeInteractions,
        ),
    ];

    switch (framework) {
      case WorkspaceDevFramework.flutter:
        final buf = StringBuffer()
          ..writeln("import 'package:go_router/go_router.dart';")
          ..writeln('')
          ..writeln('final devStudioRouter = GoRouter(')
          ..writeln('  routes: [');
        for (var i = 0; i < routes.length; i++) {
          final r = routes[i];
          final path = i == 0 ? '/' : '/${r.slug}';
          buf
            ..writeln('    GoRoute(')
            ..writeln("      path: '$path',")
            ..writeln(
              '      builder: (context, state) => const ${r.name}Screen(),',
            )
            ..writeln('    ),');
        }
        buf
          ..writeln('  ],')
          ..writeln(');');
        return buf.toString();

      case WorkspaceDevFramework.nextjs:
        final buf = StringBuffer()..writeln('// Next.js App Router structure');
        for (var i = 0; i < routes.length; i++) {
          final r = routes[i];
          final path = i == 0 ? 'app/page.tsx' : 'app/${r.slug}/page.tsx';
          buf.writeln('// $path -> export default function ${r.name}Page() {}');
        }
        return buf.toString();

      case WorkspaceDevFramework.swiftui:
        final buf = StringBuffer()..writeln('enum AppRoute: Hashable {');
        for (final r in routes) {
          buf.writeln('  case ${DevLayoutIrBuilder.camelIdentifier(r.name)}');
        }
        buf.writeln('}');
        return buf.toString();

      default:
        final buf = StringBuffer()..writeln('export const appRoutes = [');
        for (var i = 0; i < routes.length; i++) {
          final r = routes[i];
          final path = i == 0 ? '/' : '/${r.slug}';
          buf.writeln("  { path: '$path', component: '${r.name}' },");
        }
        buf.writeln('] as const;');
        return buf.toString();
    }
  }

  /// Generates a human-readable engineering SPEC.md for the selection.
  static String generateSpecMarkdown({
    required DevIrNode ir,
    required WorkspaceDevFramework framework,
    required DevCodegenOptions options,
    List<DevSpecAnnotation> annotations = const [],
    Map<String, dynamic>? mockData,
  }) {
    final buf = StringBuffer()
      ..writeln('# ${ir.name} Specification')
      ..writeln('')
      ..writeln(
        '- **Target Framework:** ${framework.label} (${framework.subtitle})',
      )
      ..writeln(
        '- **Dimensions:** ${options.unit.format(ir.width, remBase: options.remBase, scale: options.scale)} × ${options.unit.format(ir.height, remBase: options.remBase, scale: options.scale)}',
      )
      ..writeln(
        '- **Layout:** ${ir.layoutMode.name} (gap: ${options.unit.format(ir.gap, remBase: options.remBase, scale: options.scale)})',
      )
      ..writeln('- **Nodes in Subtree:** ${ir.subtreeCount}');

    if (ir.codeConnect != null) {
      buf
        ..writeln('')
        ..writeln('## Code Connect')
        ..writeln('- **Component:** `${ir.codeConnect!.componentName}`')
        ..writeln('- **Import:** `${ir.codeConnect!.packageImport}`');
    }

    if (annotations.isNotEmpty) {
      buf
        ..writeln('')
        ..writeln('## Engineering Annotations');
      for (final a in annotations) {
        final mark = a.resolved ? '[x]' : '[ ]';
        buf.writeln('- $mark **[${a.category.label}] ${a.title}**: ${a.body}');
      }
    }

    if (mockData != null && mockData.isNotEmpty) {
      buf
        ..writeln('')
        ..writeln('## Mock Payload')
        ..writeln('```json')
        ..writeln(const JsonEncoder.withIndent('  ').convert(mockData))
        ..writeln('```');
    }

    return buf.toString();
  }

  // ---------------------------------------------------------------------------
  // Private emitters
  // ---------------------------------------------------------------------------

  static String _cleanComponentName(
    String identifier,
    WorkspaceDevFramework framework,
  ) {
    final base = identifier.isEmpty ? 'CanvasSection' : identifier;
    if (framework == WorkspaceDevFramework.flutter) {
      if (base.endsWith('Widget') ||
          base.endsWith('View') ||
          base.endsWith('Card')) {
        return base;
      }
      return '${base}Widget';
    }
    if (framework == WorkspaceDevFramework.swiftui) {
      if (base.endsWith('View')) return base;
      return '${base}View';
    }
    return base;
  }

  static String _emitFlutter(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    Map<String, dynamic>? mockData,
  }) {
    final imports = <String>["import 'package:flutter/material.dart';"];
    _collectCodeConnectImports(
      root,
      imports,
      isDart: true,
      enabled: options.useCodeConnect,
    );

    final propsFields = StringBuffer();
    final ctorParams = StringBuffer('super.key');
    if (options.includeDataBindings &&
        mockData != null &&
        mockData.isNotEmpty) {
      for (final entry in mockData.entries) {
        final field = DevLayoutIrBuilder.camelIdentifier(entry.key);
        final dartType = _dartTypeOf(entry.value);
        propsFields.writeln('  final $dartType $field;');
        ctorParams.write(', required this.$field');
      }
    }

    final body = _flutterNode(root, indent: 4, options: options, isRoot: true);
    final buf = StringBuffer();
    for (final imp in imports) {
      buf.writeln(imp);
    }
    buf
      ..writeln('')
      ..writeln('class $compName extends StatelessWidget {');
    if (propsFields.isNotEmpty) {
      buf
        ..write(propsFields)
        ..writeln('');
    }
    buf
      ..writeln('  const $compName({$ctorParams});')
      ..writeln('')
      ..writeln('  @override')
      ..writeln('  Widget build(BuildContext context) {')
      ..writeln('    return $body;')
      ..writeln('  }')
      ..writeln('}');
    return buf.toString().trimRight();
  }

  static String _flutterNode(
    DevIrNode node, {
    required int indent,
    required DevCodegenOptions options,
    bool isRoot = false,
  }) {
    final pad = ' ' * indent;
    if (options.useCodeConnect && node.codeConnect != null) {
      final cc = node.codeConnect!;
      if (cc.snippetTemplate.trim().isNotEmpty) {
        return cc.snippetTemplate.trim();
      }
      final args = [
        for (final entry in cc.propBindings.entries)
          '${entry.key}: ${entry.value}',
        if (node.text != null && node.text!.isNotEmpty)
          "label: '${_escapeDart(node.text!)}'",
      ].join(', ');
      return '${cc.componentName}($args)';
    }

    if (node.nodeType == NodeType.text &&
        node.children.isEmpty &&
        node.backgroundColor == null) {
      return _flutterTextExpr(node, options: options);
    }

    final w = (node.width * options.scale).round();
    final h = (node.height * options.scale).round();
    final decLines = <String>[];
    if (node.backgroundColor != null) {
      if (node.gradientEndColor != null) {
        decLines.add(
          'gradient: const LinearGradient(colors: [Color(${DevLayoutIrBuilder.dartHexColor(node.backgroundColor!)}), Color(${DevLayoutIrBuilder.dartHexColor(node.gradientEndColor!)})]),',
        );
      } else {
        decLines.add(
          'color: ${_flutterColorExpr(node.backgroundColor!, node.backgroundTokenName, options)},',
        );
      }
    }
    if (node.cornerRadius > 0) {
      decLines.add(
        'borderRadius: BorderRadius.circular(${(node.cornerRadius * options.scale).round()}),',
      );
    }
    if (node.borderColor != null && node.borderWidth > 0) {
      decLines.add(
        'border: Border.all(color: ${_flutterColorExpr(node.borderColor!, node.borderTokenName, options)}, width: ${node.borderWidth.toStringAsFixed(1)}),',
      );
    }
    if (node.shadow != null) {
      final s = node.shadow!;
      decLines.add(
        'boxShadow: const [BoxShadow(color: Color(${DevLayoutIrBuilder.dartHexColor(s.color)}), blurRadius: ${s.blurRadius.round()}, offset: Offset(${s.offsetX.round()}, ${s.offsetY.round()}))],',
      );
    }

    final childExpr = _flutterChildExpr(
      node,
      indent: indent + 2,
      options: options,
    );
    final buf = StringBuffer()..writeln('Container(');
    if (isRoot ||
        node.layoutMode == DevIrLayoutMode.stack ||
        node.children.isEmpty) {
      buf
        ..writeln('$pad  width: $w,')
        ..writeln('$pad  height: $h,');
    }
    if (!node.padding.isZero) {
      buf.writeln(
        '$pad  padding: ${_flutterPadding(node.padding, options.scale)},',
      );
    }
    if (decLines.isNotEmpty) {
      buf.writeln('$pad  decoration: BoxDecoration(');
      for (final line in decLines) {
        buf.writeln('$pad    $line');
      }
      buf.writeln('$pad  ),');
    }
    if (childExpr != null) {
      buf.writeln('$pad  child: $childExpr,');
    }
    buf.write('$pad)');

    var expr = buf.toString();
    if (node.opacity < 0.999) {
      expr =
          'Opacity(opacity: ${node.opacity.toStringAsFixed(2)}, child: $expr)';
    }
    if (node.semanticTag == 'button' && !isRoot) {
      expr = 'InkWell(onTap: () {}, child: $expr)';
    }
    return expr;
  }

  static String? _flutterChildExpr(
    DevIrNode node, {
    required int indent,
    required DevCodegenOptions options,
  }) {
    final pad = ' ' * indent;
    if (node.children.isEmpty) {
      if (node.nodeType == NodeType.image) {
        return "Image.asset('${_escapeDart(node.imageSource ?? 'assets/image.png')}', fit: BoxFit.cover)";
      }
      if (node.text != null && node.text!.isNotEmpty) {
        return _flutterTextExpr(node, options: options);
      }
      return null;
    }

    if (node.layoutMode == DevIrLayoutMode.stack) {
      final buf = StringBuffer()
        ..writeln('Stack(')
        ..writeln('$pad  children: [');
      for (final child in node.children) {
        buf
          ..writeln('$pad    Positioned(')
          ..writeln('$pad      left: ${child.localX.round()},')
          ..writeln('$pad      top: ${child.localY.round()},')
          ..writeln('$pad      width: ${child.width.round()},')
          ..writeln('$pad      height: ${child.height.round()},')
          ..writeln(
            '$pad      child: ${_flutterNode(child, indent: indent + 6, options: options)},',
          )
          ..writeln('$pad    ),');
      }
      buf
        ..writeln('$pad  ],')
        ..write('$pad)');
      return buf.toString();
    }

    final widgetName = node.layoutMode == DevIrLayoutMode.row
        ? 'Row'
        : 'Column';
    final gapPx = (node.gap * options.scale).round();
    final buf = StringBuffer()
      ..writeln('$widgetName(')
      ..writeln('$pad  mainAxisSize: MainAxisSize.min,')
      ..writeln('$pad  crossAxisAlignment: CrossAxisAlignment.start,');
    if (gapPx > 0) {
      buf.writeln('$pad  spacing: $gapPx,');
    }
    buf.writeln('$pad  children: [');
    for (final child in node.children) {
      if (options.includeComments) {
        buf.writeln(
          '$pad    // ${child.name} (${child.width.round()}×${child.height.round()})',
        );
      }
      buf.writeln(
        '$pad    ${_flutterNode(child, indent: indent + 4, options: options)},',
      );
    }
    buf
      ..writeln('$pad  ],')
      ..write('$pad)');
    return buf.toString();
  }

  static String _flutterTextExpr(
    DevIrNode node, {
    required DevCodegenOptions options,
  }) {
    final t = node.typography ?? const DevTypographySpec();
    final textExpr = options.includeDataBindings && node.dataBindingKey != null
        ? DevLayoutIrBuilder.camelIdentifier(node.dataBindingKey!)
        : "'${_escapeDart(node.text ?? node.name)}'";
    final styleParts = <String>[
      'color: ${_flutterColorExpr(t.color, node.textTokenName, options)}',
      'fontSize: ${(t.fontSize * options.scale).toStringAsFixed(1)}',
      if (t.fontWeight != FontWeight.w400)
        'fontWeight: FontWeight.w${t.fontWeight.value}',
      if (t.italic) 'fontStyle: FontStyle.italic',
      if (t.letterSpacing != 0)
        'letterSpacing: ${t.letterSpacing.toStringAsFixed(2)}',
    ];
    return 'Text($textExpr, style: TextStyle(${styleParts.join(', ')}))';
  }

  static String _flutterColorExpr(
    Color color,
    String? tokenName,
    DevCodegenOptions options,
  ) {
    if (options.useDesignTokens && tokenName != null) {
      return 'DesignTokens.${DevLayoutIrBuilder.camelIdentifier(tokenName)} /* ${DevLayoutIrBuilder.hexColor(color)} */';
    }
    return 'const Color(${DevLayoutIrBuilder.dartHexColor(color)})';
  }

  static String _flutterPadding(DevBoxInsets p, double scale) {
    final t = (p.top * scale).round();
    final r = (p.right * scale).round();
    final b = (p.bottom * scale).round();
    final l = (p.left * scale).round();
    if (t == r && r == b && b == l) return 'const EdgeInsets.all($t)';
    if (t == b && l == r) {
      return 'const EdgeInsets.symmetric(horizontal: $l, vertical: $t)';
    }
    return 'const EdgeInsets.fromLTRB($l, $t, $r, $b)';
  }

  static String _emitReact(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    required bool isNext,
    Map<String, dynamic>? mockData,
  }) {
    final imports = <String>[if (!isNext) "import React from 'react';"];
    _collectCodeConnectImports(
      root,
      imports,
      isDart: false,
      enabled: options.useCodeConnect,
    );

    final buf = StringBuffer();
    if (isNext && (root.hasAnyInteractive || root.hasAnyMotion)) {
      buf.writeln("'use client';");
    }
    for (final imp in imports) {
      buf.writeln(imp);
    }

    final hasProps =
        options.includeDataBindings && mockData != null && mockData.isNotEmpty;
    if (hasProps) {
      buf
        ..writeln('')
        ..writeln('export interface ${compName}Props {');
      for (final entry in mockData.entries) {
        buf.writeln(
          '  ${DevLayoutIrBuilder.camelIdentifier(entry.key)}: ${_tsTypeOf(entry.value)};',
        );
      }
      buf.writeln('}');
    }

    final propsSig = hasProps
        ? '{ ${mockData.keys.map(DevLayoutIrBuilder.camelIdentifier).join(', ')} }: ${compName}Props'
        : '';
    final exportPrefix = isNext ? 'export default function' : 'export function';

    buf
      ..writeln('')
      ..writeln('$exportPrefix $compName($propsSig) {')
      ..writeln('  return (')
      ..writeln(
        _jsxNode(
          root,
          indent: 4,
          options: options,
          useTailwind: isNext,
          isAbsolute: false,
        ),
      )
      ..writeln('  );')
      ..writeln('}');
    return buf.toString().trimRight();
  }

  static String _jsxNode(
    DevIrNode node, {
    required int indent,
    required DevCodegenOptions options,
    required bool useTailwind,
    required bool isAbsolute,
  }) {
    final pad = ' ' * indent;
    if (options.useCodeConnect && node.codeConnect != null) {
      final cc = node.codeConnect!;
      if (cc.snippetTemplate.trim().isNotEmpty) {
        return '$pad${cc.snippetTemplate.trim()}';
      }
      final attrs = [
        for (final entry in cc.propBindings.entries)
          '${entry.key}={${entry.value}}',
      ].join(' ');
      final inner = node.text != null && node.text!.isNotEmpty
          ? _escapeHtml(node.text!)
          : '';
      return inner.isEmpty
          ? '$pad<${cc.componentName}${attrs.isEmpty ? '' : ' $attrs'} />'
          : '$pad<${cc.componentName}${attrs.isEmpty ? '' : ' $attrs'}>$inner</${cc.componentName}>';
    }

    final tag = node.semanticTag;
    if (tag == 'img') {
      final alt = _escapeAttr(node.imageAlt ?? node.name);
      final src = _escapeAttr(node.imageSource ?? '/assets/image.png');
      return '$pad<img src="$src" alt="$alt" width={${node.width.round()}} height={${node.height.round()}} className="object-cover rounded-[${node.cornerRadius.round()}px]" />';
    }

    final classes = useTailwind
        ? _tailwindClasses(node, options: options, isAbsolute: isAbsolute)
        : '';
    final styleEntries = useTailwind
        ? <String>[
            if (isAbsolute) ...[
              'left: ${node.localX.round()}',
              'top: ${node.localY.round()}',
            ],
          ]
        : _reactInlineStyleEntries(
            node,
            options: options,
            isAbsolute: isAbsolute,
          );

    final attrParts = <String>[
      if (classes.isNotEmpty) 'className="$classes"',
      if (styleEntries.isNotEmpty) 'style={{ ${styleEntries.join(', ')} }}',
      if (tag == 'button') 'type="button"',
    ];
    final openTag = attrParts.isEmpty
        ? '<$tag>'
        : '<$tag ${attrParts.join(' ')}>';

    if (node.children.isEmpty) {
      final content = options.includeDataBindings && node.dataBindingKey != null
          ? '{${DevLayoutIrBuilder.camelIdentifier(node.dataBindingKey!)}}'
          : _escapeHtml(node.text ?? node.name);
      return '$pad$openTag$content</$tag>';
    }

    final buf = StringBuffer()..writeln('$pad$openTag');
    for (final child in node.children) {
      buf.writeln(
        _jsxNode(
          child,
          indent: indent + 2,
          options: options,
          useTailwind: useTailwind,
          isAbsolute: node.layoutMode == DevIrLayoutMode.stack,
        ),
      );
    }
    buf.write('$pad</$tag>');
    return buf.toString();
  }

  static String _emitTailwindHtml(
    DevIrNode root, {
    required DevCodegenOptions options,
  }) {
    String walk(DevIrNode node, int indent, bool isAbsolute) {
      final pad = ' ' * indent;
      final tag = node.semanticTag;
      final cls = _tailwindClasses(
        node,
        options: options,
        isAbsolute: isAbsolute,
      );
      if (tag == 'img') {
        return '$pad<img src="${_escapeAttr(node.imageSource ?? '/assets/image.png')}" alt="${_escapeAttr(node.imageAlt ?? node.name)}" class="$cls" />';
      }
      if (node.children.isEmpty) {
        return '$pad<$tag class="$cls">${_escapeHtml(node.text ?? node.name)}</$tag>';
      }
      final buf = StringBuffer()..writeln('$pad<$tag class="$cls">');
      for (final c in node.children) {
        buf.writeln(
          walk(c, indent + 2, node.layoutMode == DevIrLayoutMode.stack),
        );
      }
      buf.write('$pad</$tag>');
      return buf.toString();
    }

    return walk(root, 0, false);
  }

  static String _emitHtmlCss(
    DevIrNode root, {
    required DevCodegenOptions options,
  }) {
    final css = StringBuffer();
    var idx = 0;

    String walk(DevIrNode node, int indent, bool isAbsolute) {
      final pad = ' ' * indent;
      final isRoot = idx == 0;
      final slug = DevLayoutIrBuilder.snakeIdentifier(
        node.name,
      ).replaceAll('_', '-');
      final cls = isRoot ? 'canvas-node' : '$slug-$idx';
      idx++;

      css.writeln('.$cls {');
      if (isAbsolute) {
        css.writeln('  position: absolute;');
        css.writeln(
          '  left: ${options.unit.format(node.localX, remBase: options.remBase, scale: options.scale)};',
        );
        css.writeln(
          '  top: ${options.unit.format(node.localY, remBase: options.remBase, scale: options.scale)};',
        );
      } else if (node.layoutMode == DevIrLayoutMode.stack) {
        css.writeln('  position: relative;');
      }
      css.writeln(
        '  width: ${options.unit.format(node.width, remBase: options.remBase, scale: options.scale)};',
      );
      css.writeln(
        '  min-height: ${options.unit.format(node.height, remBase: options.remBase, scale: options.scale)};',
      );
      if (node.backgroundColor != null) {
        css.writeln(
          '  background: ${_cssColorExpr(node.backgroundColor!, node.backgroundTokenName, options)};',
        );
      }
      if (node.borderColor != null && node.borderWidth > 0) {
        css.writeln(
          '  border: ${node.borderWidth.toStringAsFixed(1)}px ${node.isDashedBorder ? 'dashed' : 'solid'} ${_cssColorExpr(node.borderColor!, node.borderTokenName, options)};',
        );
      }
      if (node.cornerRadius > 0) {
        css.writeln(
          '  border-radius: ${options.unit.format(node.cornerRadius, remBase: options.remBase, scale: options.scale)};',
        );
      }
      if (!node.padding.isZero) {
        css.writeln(
          '  padding: ${options.unit.format(node.padding.top, remBase: options.remBase, scale: options.scale)} '
          '${options.unit.format(node.padding.right, remBase: options.remBase, scale: options.scale)} '
          '${options.unit.format(node.padding.bottom, remBase: options.remBase, scale: options.scale)} '
          '${options.unit.format(node.padding.left, remBase: options.remBase, scale: options.scale)};',
        );
      }
      if (node.layoutMode == DevIrLayoutMode.row ||
          node.layoutMode == DevIrLayoutMode.column) {
        css.writeln('  display: flex;');
        css.writeln(
          '  flex-direction: ${node.layoutMode == DevIrLayoutMode.row ? 'row' : 'column'};',
        );
        if (node.gap > 0) {
          css.writeln(
            '  gap: ${options.unit.format(node.gap, remBase: options.remBase, scale: options.scale)};',
          );
        }
      }
      if (node.typography != null) {
        final t = node.typography!;
        css.writeln(
          '  color: ${_cssColorExpr(t.color, node.textTokenName, options)};',
        );
        css.writeln(
          '  font-size: ${options.unit.formatFont(t.fontSize, remBase: options.remBase, scale: options.scale)};',
        );
        css.writeln('  font-weight: ${t.fontWeight.value};');
      }
      css.writeln('}\n');

      final tag = isRoot ? 'div' : node.semanticTag;
      if (node.children.isEmpty) {
        return '$pad<$tag class="$cls">${_escapeHtml(node.text ?? node.name)}</$tag>';
      }
      final buf = StringBuffer()..writeln('$pad<$tag class="$cls">');
      for (final c in node.children) {
        buf.writeln(
          walk(c, indent + 2, node.layoutMode == DevIrLayoutMode.stack),
        );
      }
      buf.write('$pad</$tag>');
      return buf.toString();
    }

    final html = walk(root, 0, false);
    return '''<!-- ${root.name} -->
$html

<style>
${css.toString().trimRight()}
</style>''';
  }

  static String _emitVue(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    Map<String, dynamic>? mockData,
  }) {
    final htmlAndCss = _emitHtmlCss(root, options: options);
    final splitIdx = htmlAndCss.indexOf('<style>');
    final template = splitIdx >= 0
        ? htmlAndCss.substring(0, splitIdx).trim()
        : htmlAndCss;
    final styleBlock = splitIdx >= 0
        ? htmlAndCss
              .substring(splitIdx)
              .replaceFirst('<style>', '<style scoped>')
        : '<style scoped></style>';
    final propsBuf = StringBuffer();
    if (options.includeDataBindings &&
        mockData != null &&
        mockData.isNotEmpty) {
      propsBuf.writeln('defineProps<{');
      for (final entry in mockData.entries) {
        propsBuf.writeln(
          '  ${DevLayoutIrBuilder.camelIdentifier(entry.key)}: ${_tsTypeOf(entry.value)};',
        );
      }
      propsBuf.writeln('}>();');
    } else {
      propsBuf.writeln("const componentLabel = '${_escapeDart(root.name)}';");
    }
    return '''<script setup lang="ts">
${propsBuf.toString().trimRight()}
</script>

<template>
$template
</template>

$styleBlock''';
  }

  static String _emitSvelte(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    Map<String, dynamic>? mockData,
  }) {
    final htmlAndCss = _emitHtmlCss(root, options: options);
    final props = mockData != null && mockData.isNotEmpty
        ? '  let { ${mockData.keys.map(DevLayoutIrBuilder.camelIdentifier).join(', ')} } = \$props();'
        : "  let title = \$state('${_escapeDart(root.name)}');";
    return '''<script lang="ts">
$props
</script>

$htmlAndCss''';
  }

  static String _emitSwiftUi(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    Map<String, dynamic>? mockData,
  }) {
    final propsBuf = StringBuffer();
    if (options.includeDataBindings &&
        mockData != null &&
        mockData.isNotEmpty) {
      for (final entry in mockData.entries) {
        propsBuf.writeln(
          '  let ${DevLayoutIrBuilder.camelIdentifier(entry.key)}: ${_swiftTypeOf(entry.value)}',
        );
      }
    }

    String emitNode(DevIrNode node, int indent) {
      final pad = ' ' * indent;
      final buf = StringBuffer();
      if (node.children.isEmpty) {
        final txt = options.includeDataBindings && node.dataBindingKey != null
            ? DevLayoutIrBuilder.camelIdentifier(node.dataBindingKey!)
            : '"${_escapeSwift(node.text ?? node.name)}"';
        buf.writeln('${pad}Text($txt)');
        if (node.typography != null) {
          final t = node.typography!;
          buf.writeln(
            '$pad  .font(.system(size: ${(t.fontSize * options.scale).round()}, weight: ${_swiftWeight(t.fontWeight)}))',
          );
          buf.writeln(
            '$pad  .foregroundStyle(Color(hex: "${DevLayoutIrBuilder.hexColor(t.color)}"))',
          );
        }
      } else {
        final container = switch (node.layoutMode) {
          DevIrLayoutMode.row =>
            'HStack(alignment: .center, spacing: ${node.gap.round()})',
          DevIrLayoutMode.stack => 'ZStack(alignment: .topLeading)',
          _ => 'VStack(alignment: .leading, spacing: ${node.gap.round()})',
        };
        buf.writeln('$pad$container {');
        for (final c in node.children) {
          buf.writeln(emitNode(c, indent + 2));
        }
        buf.writeln('$pad}');
      }
      if (!node.padding.isZero) {
        buf.writeln('$pad  .padding(${node.padding.top.round()})');
      }
      if (node == root || node.children.isNotEmpty) {
        buf.writeln(
          '$pad  .frame(width: ${(node.width * options.scale).round()}, height: ${(node.height * options.scale).round()}, alignment: .topLeading)',
        );
      }
      if (node.backgroundColor != null) {
        buf.writeln(
          '$pad  .background(Color(hex: "${DevLayoutIrBuilder.hexColor(node.backgroundColor!)}"))',
        );
      }
      if (node.cornerRadius > 0) {
        buf.writeln(
          '$pad  .clipShape(RoundedRectangle(cornerRadius: ${node.cornerRadius.round()}))',
        );
      }
      if (node.borderColor != null && node.borderWidth > 0) {
        buf.writeln(
          '$pad  .overlay(RoundedRectangle(cornerRadius: ${node.cornerRadius.round()}).stroke(Color(hex: "${DevLayoutIrBuilder.hexColor(node.borderColor!)}"), lineWidth: ${node.borderWidth.toStringAsFixed(1)}))',
        );
      }
      return buf.toString().trimRight();
    }

    return '''import SwiftUI

struct $compName: View {
${propsBuf.isEmpty ? '' : '$propsBuf\n'}  var body: some View {
${emitNode(root, 4)}
  }
}''';
  }

  static String _emitCompose(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    Map<String, dynamic>? mockData,
  }) {
    String emitNode(DevIrNode node, int indent) {
      final pad = ' ' * indent;
      final modifiers = <String>[
        if (node == root || node.children.isNotEmpty)
          '.size(width = ${(node.width * options.scale).round()}.dp, height = ${(node.height * options.scale).round()}.dp)',
        if (node.cornerRadius > 0)
          '.clip(RoundedCornerShape(${node.cornerRadius.round()}.dp))',
        if (node.backgroundColor != null)
          '.background(Color(${DevLayoutIrBuilder.dartHexColor(node.backgroundColor!)}))',
        if (node.borderColor != null && node.borderWidth > 0)
          '.border(${node.borderWidth.toStringAsFixed(1)}.dp, Color(${DevLayoutIrBuilder.dartHexColor(node.borderColor!)}), RoundedCornerShape(${node.cornerRadius.round()}.dp))',
        if (!node.padding.isZero) '.padding(${node.padding.top.round()}.dp)',
      ];
      final modChain = modifiers.isEmpty
          ? 'Modifier'
          : 'Modifier${modifiers.join('')}';

      if (node.children.isEmpty) {
        final t = node.typography ?? const DevTypographySpec();
        return '${pad}Text(\n$pad  text = "${_escapeSwift(node.text ?? node.name)}",\n$pad  color = Color(${DevLayoutIrBuilder.dartHexColor(t.color)}),\n$pad  fontSize = ${(t.fontSize * options.scale).round()}.sp,\n$pad  modifier = $modChain,\n$pad)';
      }

      final layout = switch (node.layoutMode) {
        DevIrLayoutMode.row => 'Row',
        DevIrLayoutMode.stack => 'Box',
        _ => 'Column',
      };
      final arrangement = node.gap > 0 && layout != 'Box'
          ? (layout == 'Row'
                ? 'horizontalArrangement = Arrangement.spacedBy(${node.gap.round()}.dp), '
                : 'verticalArrangement = Arrangement.spacedBy(${node.gap.round()}.dp), ')
          : '';
      final buf = StringBuffer()
        ..writeln('$pad$layout(${arrangement}modifier = $modChain) {');
      for (final c in node.children) {
        buf.writeln(emitNode(c, indent + 2));
      }
      buf.write('$pad}');
      return buf.toString();
    }

    return '''import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun $compName() {
${emitNode(root, 2)}
}''';
  }

  static String _emitReactNative(
    DevIrNode root,
    String compName, {
    required DevCodegenOptions options,
    Map<String, dynamic>? mockData,
  }) {
    String emitNode(DevIrNode node, int indent) {
      final pad = ' ' * indent;
      final styles = <String>[
        if (node == root || node.children.isNotEmpty) ...[
          'width: ${(node.width * options.scale).round()}',
          'minHeight: ${(node.height * options.scale).round()}',
        ],
        if (node.backgroundColor != null)
          "backgroundColor: '${DevLayoutIrBuilder.hexColor(node.backgroundColor!)}'",
        if (node.borderColor != null && node.borderWidth > 0) ...[
          "borderColor: '${DevLayoutIrBuilder.hexColor(node.borderColor!)}'",
          'borderWidth: ${node.borderWidth.toStringAsFixed(1)}',
        ],
        if (node.cornerRadius > 0) 'borderRadius: ${node.cornerRadius.round()}',
        if (!node.padding.isZero) 'padding: ${node.padding.top.round()}',
        if (node.layoutMode == DevIrLayoutMode.row) "flexDirection: 'row'",
        if (node.gap > 0) 'gap: ${node.gap.round()}',
      ];
      if (node.children.isEmpty) {
        final t = node.typography ?? const DevTypographySpec();
        return "$pad<Text style={{ color: '${DevLayoutIrBuilder.hexColor(t.color)}', fontSize: ${(t.fontSize * options.scale).round()}, fontWeight: '${t.fontWeight.value}' }}>${_escapeHtml(node.text ?? node.name)}</Text>";
      }
      final buf = StringBuffer()
        ..writeln('$pad<View style={{ ${styles.join(', ')} }}>');
      for (final c in node.children) {
        buf.writeln(emitNode(c, indent + 2));
      }
      buf.write('$pad</View>');
      return buf.toString();
    }

    return '''import React from 'react';
import { Text, View } from 'react-native';

export function $compName() {
  return (
${emitNode(root, 4)}
  );
}''';
  }

  static List<String> _reactInlineStyleEntries(
    DevIrNode node, {
    required DevCodegenOptions options,
    required bool isAbsolute,
  }) {
    final entries = <String>[];
    if (isAbsolute) {
      entries.add("position: 'absolute'");
      entries.add('left: ${node.localX.round()}');
      entries.add('top: ${node.localY.round()}');
    }
    entries.add('width: ${(node.width * options.scale).round()}');
    entries.add('minHeight: ${(node.height * options.scale).round()}');
    if (node.backgroundColor != null) {
      entries.add(
        "backgroundColor: '${_cssColorExpr(node.backgroundColor!, node.backgroundTokenName, options)}'",
      );
    }
    if (node.borderColor != null && node.borderWidth > 0) {
      entries.add(
        "border: '${node.borderWidth.toStringAsFixed(1)}px solid ${_cssColorExpr(node.borderColor!, node.borderTokenName, options)}'",
      );
    }
    if (node.cornerRadius > 0) {
      entries.add('borderRadius: ${node.cornerRadius.round()}');
    }
    if (node.typography != null) {
      entries.add(
        "color: '${_cssColorExpr(node.typography!.color, node.textTokenName, options)}'",
      );
      entries.add(
        'fontSize: ${(node.typography!.fontSize * options.scale).round()}',
      );
    }
    if (node.layoutMode == DevIrLayoutMode.row ||
        node.layoutMode == DevIrLayoutMode.column) {
      entries.add("display: 'flex'");
      entries.add(
        "flexDirection: '${node.layoutMode == DevIrLayoutMode.row ? 'row' : 'column'}'",
      );
      if (node.gap > 0) entries.add('gap: ${node.gap.round()}');
    }
    if (!node.padding.isZero) {
      entries.add('padding: ${node.padding.top.round()}');
    }
    return entries;
  }

  static String _tailwindClasses(
    DevIrNode node, {
    required DevCodegenOptions options,
    required bool isAbsolute,
  }) {
    final cls = <String>[
      if (isAbsolute)
        'absolute'
      else if (node.layoutMode == DevIrLayoutMode.stack)
        'relative',
      'w-[${(node.width * options.scale).round()}px]',
      'min-h-[${(node.height * options.scale).round()}px]',
      if (node.layoutMode == DevIrLayoutMode.row) 'flex flex-row',
      if (node.layoutMode == DevIrLayoutMode.column) 'flex flex-col',
      if (node.gap > 0) 'gap-[${(node.gap * options.scale).round()}px]',
      if (!node.padding.isZero)
        'p-[${(node.padding.top * options.scale).round()}px]',
      if (node.cornerRadius > 0)
        'rounded-[${(node.cornerRadius * options.scale).round()}px]',
      if (node.backgroundColor != null)
        options.useDesignTokens && node.backgroundTokenName != null
            ? 'bg-[var(${DevLayoutIrBuilder.cssVarName(node.backgroundTokenName!)})]'
            : 'bg-[${DevLayoutIrBuilder.hexColor(node.backgroundColor!)}]',
      if (node.borderColor != null && node.borderWidth > 0)
        'border border-[${DevLayoutIrBuilder.hexColor(node.borderColor!)}]',
      if (node.typography != null) ...[
        'text-[${DevLayoutIrBuilder.hexColor(node.typography!.color)}]',
        'text-[${(node.typography!.fontSize * options.scale).round()}px]',
        if (node.typography!.fontWeight.value >= 700)
          'font-bold'
        else if (node.typography!.fontWeight.value >= 600)
          'font-semibold'
        else if (node.typography!.fontWeight.value >= 500)
          'font-medium',
      ],
    ];
    return cls.join(' ');
  }

  static String _cssColorExpr(
    Color color,
    String? tokenName,
    DevCodegenOptions options,
  ) {
    final hex = DevLayoutIrBuilder.hexColor(color);
    if (options.useDesignTokens && tokenName != null) {
      return 'var(${DevLayoutIrBuilder.cssVarName(tokenName)}, $hex)';
    }
    return hex;
  }

  static void _collectCodeConnectImports(
    DevIrNode node,
    List<String> out, {
    required bool isDart,
    required bool enabled,
  }) {
    if (!enabled) return;
    if (node.codeConnect != null &&
        node.codeConnect!.packageImport.isNotEmpty) {
      final line = isDart
          ? "import '${node.codeConnect!.packageImport}';"
          : "import { ${node.codeConnect!.componentName} } from '${node.codeConnect!.packageImport}';";
      if (!out.contains(line)) out.add(line);
    }
    for (final c in node.children) {
      _collectCodeConnectImports(c, out, isDart: isDart, enabled: enabled);
    }
  }

  static String _generateTypeScriptModel(
    String name,
    Map<String, dynamic> map,
  ) {
    final buf = StringBuffer()..writeln('export interface $name {');
    for (final entry in map.entries) {
      buf.writeln(
        '  ${DevLayoutIrBuilder.camelIdentifier(entry.key)}: ${_tsTypeOf(entry.value)};',
      );
    }
    buf.writeln('}');
    return buf.toString();
  }

  static String _generateDartModel(String name, Map<String, dynamic> map) {
    final buf = StringBuffer()..writeln('class $name {');
    for (final entry in map.entries) {
      buf.writeln(
        '  final ${_dartTypeOf(entry.value)} ${DevLayoutIrBuilder.camelIdentifier(entry.key)};',
      );
    }
    buf
      ..writeln('')
      ..writeln('  const $name({');
    for (final entry in map.entries) {
      buf.writeln(
        '    required this.${DevLayoutIrBuilder.camelIdentifier(entry.key)},',
      );
    }
    buf
      ..writeln('  });')
      ..writeln('}');
    return buf.toString();
  }

  static String _dartTypeOf(Object? value) {
    if (value is bool) return 'bool';
    if (value is int) return 'int';
    if (value is num) return 'double';
    if (value is List) return 'List<dynamic>';
    if (value is Map) return 'Map<String, dynamic>';
    return 'String';
  }

  static String _tsTypeOf(Object? value) {
    if (value is bool) return 'boolean';
    if (value is num) return 'number';
    if (value is List) return 'unknown[]';
    if (value is Map) return 'Record<string, unknown>';
    return 'string';
  }

  static String _swiftTypeOf(Object? value) {
    if (value is bool) return 'Bool';
    if (value is int) return 'Int';
    if (value is num) return 'Double';
    return 'String';
  }

  static String _swiftWeight(FontWeight w) => switch (w.value) {
    >= 700 => '.bold',
    >= 600 => '.semibold',
    >= 500 => '.medium',
    _ => '.regular',
  };

  static String _cssEasing(MotionEasing e) => switch (e) {
    MotionEasing.linear => 'linear',
    MotionEasing.easeIn => 'cubic-bezier(0.55, 0.055, 0.675, 0.19)',
    MotionEasing.easeOut => 'cubic-bezier(0.19, 1, 0.22, 1)',
    MotionEasing.easeInOut => 'cubic-bezier(0.45, 0, 0.55, 1)',
    MotionEasing.spring => 'cubic-bezier(0.175, 0.885, 0.32, 1.1)',
    MotionEasing.bounce => 'cubic-bezier(0.34, 1.56, 0.64, 1)',
    MotionEasing.step => 'steps(1, end)',
    MotionEasing.cubicBezier => 'cubic-bezier(0.42, 0, 0.58, 1)',
  };

  static String _cssEasingForKeyframe(MotionKeyframe kf) {
    if (kf.easing == MotionEasing.cubicBezier && kf.cubicBezier != null) {
      final b = kf.cubicBezier!;
      return 'cubic-bezier(${b.x1.toStringAsFixed(3)}, ${b.y1.toStringAsFixed(3)}, ${b.x2.toStringAsFixed(3)}, ${b.y2.toStringAsFixed(3)})';
    }
    return _cssEasing(kf.easing);
  }

  static String _framerEase(MotionEasing e) => switch (e) {
    MotionEasing.linear => 'linear',
    MotionEasing.easeIn => 'easeIn',
    MotionEasing.easeOut => 'easeOut',
    MotionEasing.spring => 'backOut',
    _ => 'easeInOut',
  };

  static String _framerSegmentEase(MotionKeyframe kf) {
    if (kf.easing == MotionEasing.cubicBezier && kf.cubicBezier != null) {
      final b = kf.cubicBezier!;
      return '[${b.x1.toStringAsFixed(3)}, ${b.y1.toStringAsFixed(3)}, ${b.x2.toStringAsFixed(3)}, ${b.y2.toStringAsFixed(3)}]';
    }
    return switch (kf.easing) {
      MotionEasing.linear => "'linear'",
      MotionEasing.easeIn => "'easeIn'",
      MotionEasing.easeOut => "'easeOut'",
      MotionEasing.easeInOut => "'easeInOut'",
      MotionEasing.spring => '[0.175, 0.885, 0.32, 1.1]',
      MotionEasing.bounce => '[0.34, 1.56, 0.64, 1.0]',
      MotionEasing.step => '[0, 0, 0, 1]',
      MotionEasing.cubicBezier => '[0.42, 0, 0.58, 1]',
    };
  }

  static String _gsapEase(MotionEasing e) => switch (e) {
    MotionEasing.linear => 'none',
    MotionEasing.easeIn => 'power2.in',
    MotionEasing.easeOut => 'power3.out',
    MotionEasing.spring => 'back.out(1.4)',
    MotionEasing.bounce => 'bounce.out',
    MotionEasing.step => 'steps(1)',
    _ => 'power2.inOut',
  };

  static String _gsapEaseForKeyframe(MotionKeyframe kf) {
    if (kf.easing == MotionEasing.cubicBezier && kf.cubicBezier != null) {
      final b = kf.cubicBezier!;
      return 'cubic-bezier(${b.x1.toStringAsFixed(3)}, ${b.y1.toStringAsFixed(3)}, ${b.x2.toStringAsFixed(3)}, ${b.y2.toStringAsFixed(3)})';
    }
    return _gsapEase(kf.easing);
  }

  static String _flutterCurve(MotionEasing e) => switch (e) {
    MotionEasing.linear => 'Curves.linear',
    MotionEasing.easeIn => 'Curves.easeIn',
    MotionEasing.easeOut => 'Curves.easeOutCubic',
    MotionEasing.spring => 'Curves.easeOutBack',
    MotionEasing.bounce => 'Curves.bounceOut',
    MotionEasing.step => 'const Threshold(1.0)',
    MotionEasing.cubicBezier => 'const Cubic(0.42, 0.0, 0.58, 1.0)',
    _ => 'Curves.easeInOut',
  };

  static String _flutterCurveForKeyframe(MotionKeyframe kf) {
    if (kf.easing == MotionEasing.cubicBezier && kf.cubicBezier != null) {
      final b = kf.cubicBezier!;
      return 'const Cubic(${b.x1.toStringAsFixed(3)}, ${b.y1.toStringAsFixed(3)}, ${b.x2.toStringAsFixed(3)}, ${b.y2.toStringAsFixed(3)})';
    }
    return _flutterCurve(kf.easing);
  }

  static String _swiftKeyframeExpr(
    MotionKeyframe kf,
    double value,
    double durationSec,
  ) {
    final v = value.toStringAsFixed(3);
    final d = durationSec.toStringAsFixed(3);
    return switch (kf.easing) {
      MotionEasing.linear => 'LinearKeyframe($v, duration: $d)',
      MotionEasing.spring => () {
        final s = kf.springParams;
        if (s != null) {
          return 'SpringKeyframe($v, duration: $d, spring: Spring(mass: ${s.mass.toStringAsFixed(2)}, stiffness: ${s.stiffness.toStringAsFixed(1)}, damping: ${s.damping.toStringAsFixed(2)}))';
        }
        return 'SpringKeyframe($v, duration: $d, spring: .bouncy)';
      }(),
      MotionEasing.step => 'MoveKeyframe($v)',
      _ => 'CubicKeyframe($v, duration: $d)',
    };
  }

  static String _swiftAnimation(
    MotionEasing e,
    double durationSec,
  ) => switch (e) {
    MotionEasing.spring =>
      '.spring(response: ${durationSec.toStringAsFixed(2)}, dampingFraction: 0.78)',
    MotionEasing.linear =>
      '.linear(duration: ${durationSec.toStringAsFixed(2)})',
    MotionEasing.easeIn =>
      '.easeIn(duration: ${durationSec.toStringAsFixed(2)})',
    MotionEasing.easeOut =>
      '.easeOut(duration: ${durationSec.toStringAsFixed(2)})',
    _ => '.easeInOut(duration: ${durationSec.toStringAsFixed(2)})',
  };

  static String _escapeDart(String raw) => raw
      .replaceAll(r'\', r'\\')
      .replaceAll("'", r"\'")
      .replaceAll('\n', r'\n');

  static String _escapeSwift(String raw) => raw
      .replaceAll(r'\', r'\\')
      .replaceAll('"', r'\"')
      .replaceAll('\n', r'\n');

  static String _escapeHtml(String raw) => raw
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  static String _escapeAttr(String raw) =>
      _escapeHtml(raw).replaceAll('"', '&quot;');
}
