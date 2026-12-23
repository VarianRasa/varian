import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/node.dart';
import '../../domain/models/node_payload.dart';
import 'import_loss_report.dart';
import 'pptx_editable_importer.dart';

/// Best-effort reader for legacy binary PowerPoint (`.ppt`, OLE2 Compound File
/// Format) decks, converting extracted slide text groups into editable Canva &
/// Decks slide frames and text nodes.
class PptLegacyImporter {
  static const List<int> _ole2Magic = [
    0xD0,
    0xCF,
    0x11,
    0xE0,
    0xA1,
    0xB1,
    0x1A,
    0xE1,
  ];
  static const int _endOfChain = 0xFFFFFFFE;
  static const int _freeSect = 0xFFFFFFFF;
  static const int _maxStreamBytes = 32 * 1024 * 1024;
  static const int _maxSlides = 128;

  static bool looksLikeLegacyOle2(Uint8List bytes) {
    if (bytes.length < _ole2Magic.length) return false;
    for (var i = 0; i < _ole2Magic.length; i++) {
      if (bytes[i] != _ole2Magic[i]) return false;
    }
    return true;
  }

  static PptxEditableImportResult? tryImport(Uint8List bytes) {
    if (!looksLikeLegacyOle2(bytes) || bytes.length < 512) return null;
    try {
      final pptStream = _extractPowerPointDocumentStream(bytes);
      if (pptStream == null || pptStream.isEmpty) return null;

      final slideTexts = _extractSlidesText(pptStream);
      if (slideTexts.isEmpty) return null;

      final slidesToBuild = slideTexts.take(_maxSlides).toList(growable: false);
      final nodes = <CanvasNode>[];
      const slideW = 960.0;
      const slideH = 540.0;

      for (var i = 0; i < slidesToBuild.length; i++) {
        final texts = slidesToBuild[i];
        final frameId = const Uuid().v4();
        final frameX = 80.0 + i * (slideW + 64.0);
        const frameY = 80.0;

        nodes.add(
          CanvasNode(
            id: frameId,
            type: NodeType.frame,
            x: frameX,
            y: frameY,
            width: slideW,
            height: slideH,
            name: 'Slide ${i + 1}',
            payload: FramePayload(
              name: 'Slide ${i + 1}',
              background: const Color(0xFFFFFFFF),
              isLandscape: true,
            ),
          ),
        );

        var cursorY = 64.0;
        for (var j = 0; j < texts.length; j++) {
          final block = texts[j].trim();
          if (block.isEmpty) continue;
          final isHeadline = j == 0;
          final fontSize = isHeadline ? 30.0 : 18.0;
          final lineCount = block.split('\n').length.clamp(1, 10);
          final boxH = math.min(
            slideH - cursorY - 28.0,
            math.max(44.0, lineCount * fontSize * 1.45),
          );
          if (boxH < 28.0) break;

          nodes.add(
            CanvasNode(
              id: const Uuid().v4(),
              type: NodeType.text,
              x: frameX + 64.0,
              y: frameY + cursorY,
              width: slideW - 128.0,
              height: boxH,
              parentId: frameId,
              name: isHeadline ? 'Slide ${i + 1} Title' : 'Slide ${i + 1} Body',
              payload: TextPayload(
                text: block,
                fontSize: fontSize,
                fontWeight: isHeadline ? FontWeight.w700 : FontWeight.w400,
                color: isHeadline
                    ? const Color(0xFF0F172A)
                    : const Color(0xFF334155),
                lineHeight: 1.3,
              ),
            ),
          );
          cursorY += boxH + (isHeadline ? 20.0 : 14.0);
        }
      }

      if (nodes.isEmpty) return null;
      return PptxEditableImportResult(
        nodes: nodes,
        lossReport: ImportLossReport(
          format: ImportSourceFormat.pptx,
          preserved: const [
            'Slide order and grouping',
            'Legacy .ppt slide titles and body text',
          ],
          lossy: const [
            'Legacy binary .ppt styling and custom positioning are mapped to clean editable slide cards.',
          ],
          unsupported: const [
            'Legacy binary .ppt embedded vector/chart objects and animations are not imported.',
          ],
        ),
      );
    } catch (_) {
      return null;
    }
  }

  static Uint8List? _extractPowerPointDocumentStream(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    final sectorShift = data.getUint16(0x1E, Endian.little);
    if (sectorShift < 7 || sectorShift > 16) return null;
    final sectorSize = 1 << sectorShift;
    final numFatSectors = data.getUint32(0x2C, Endian.little);
    final firstDirSector = data.getUint32(0x30, Endian.little);
    final miniCutoff = data.getUint32(0x38, Endian.little);
    final firstMiniFatSector = data.getUint32(0x3C, Endian.little);
    final firstDifatSector = data.getUint32(0x44, Endian.little);
    final numDifatSectors = data.getUint32(0x48, Endian.little);

    Uint8List? sectorBytes(int sectorId) {
      final offset = 512 + sectorId * sectorSize;
      if (sectorId < 0 || offset < 0 || offset >= bytes.length) return null;
      final end = math.min(bytes.length, offset + sectorSize);
      return Uint8List.sublistView(bytes, offset, end);
    }

    // Collect FAT sector IDs from header DIFAT[0..108] + DIFAT chain.
    final fatSectors = <int>[];
    for (var i = 0; i < 109 && fatSectors.length < numFatSectors; i++) {
      final sid = data.getUint32(0x4C + i * 4, Endian.little);
      if (sid >= _endOfChain || sid == _freeSect) break;
      fatSectors.add(sid);
    }
    var difatSid = firstDifatSector;
    var difatHop = 0;
    while (difatSid < _endOfChain &&
        fatSectors.length < numFatSectors &&
        difatHop < numDifatSectors + 2 &&
        difatHop < 256) {
      difatHop++;
      final sec = sectorBytes(difatSid);
      if (sec == null || sec.length < 4) break;
      final sdata = ByteData.sublistView(sec);
      final entries = (sec.length - 4) ~/ 4;
      for (var i = 0; i < entries && fatSectors.length < numFatSectors; i++) {
        final sid = sdata.getUint32(i * 4, Endian.little);
        if (sid < _endOfChain) fatSectors.add(sid);
      }
      difatSid = sdata.getUint32(sec.length - 4, Endian.little);
    }

    // Build FAT lookup table.
    final fat = <int>[];
    for (final fatSid in fatSectors) {
      final sec = sectorBytes(fatSid);
      if (sec == null) continue;
      final sdata = ByteData.sublistView(sec);
      final count = sec.length ~/ 4;
      for (var i = 0; i < count; i++) {
        fat.add(sdata.getUint32(i * 4, Endian.little));
      }
    }

    Uint8List readChain(int startSector, int expectedLength) {
      final out = BytesBuilder(copy: false);
      final visited = <int>{};
      var curr = startSector;
      while (curr < fat.length &&
          curr < _endOfChain &&
          visited.add(curr) &&
          out.length < _maxStreamBytes) {
        final sec = sectorBytes(curr);
        if (sec == null) break;
        out.add(sec);
        if (expectedLength > 0 && out.length >= expectedLength) break;
        curr = fat[curr];
      }
      final all = out.takeBytes();
      if (expectedLength > 0 && expectedLength <= all.length) {
        return Uint8List.sublistView(all, 0, expectedLength);
      }
      return all;
    }

    final dirBytes = readChain(firstDirSector, 0);
    if (dirBytes.length < 128) return null;

    Uint8List? miniStream;
    List<int>? miniFat;

    void ensureMiniStream() {
      if (miniStream != null) return;
      final rootData = ByteData.sublistView(dirBytes, 0, 128);
      final rootStart = rootData.getUint32(0x74, Endian.little);
      final rootLen = rootData.getUint32(0x78, Endian.little);
      miniStream = readChain(rootStart, rootLen);
      final miniFatRaw = readChain(firstMiniFatSector, 0);
      final mData = ByteData.sublistView(miniFatRaw);
      miniFat = [
        for (var i = 0; i < miniFatRaw.length ~/ 4; i++)
          mData.getUint32(i * 4, Endian.little),
      ];
    }

    Uint8List readMiniChain(int startSector, int expectedLength) {
      ensureMiniStream();
      final stream = miniStream!;
      final table = miniFat!;
      final out = BytesBuilder(copy: false);
      final visited = <int>{};
      var curr = startSector;
      while (curr < table.length &&
          curr < _endOfChain &&
          visited.add(curr) &&
          out.length < _maxStreamBytes) {
        final off = curr * 64;
        if (off + 64 > stream.length) break;
        out.add(Uint8List.sublistView(stream, off, off + 64));
        if (expectedLength > 0 && out.length >= expectedLength) break;
        curr = table[curr];
      }
      final all = out.takeBytes();
      if (expectedLength > 0 && expectedLength <= all.length) {
        return Uint8List.sublistView(all, 0, expectedLength);
      }
      return all;
    }

    final entryCount = dirBytes.length ~/ 128;
    for (var i = 0; i < entryCount; i++) {
      final base = i * 128;
      final eData = ByteData.sublistView(dirBytes, base, base + 128);
      final type = dirBytes[base + 0x42];
      if (type != 2) continue; // User stream
      final nameByteLen = math.min(64, eData.getUint16(0x40, Endian.little));
      final codeUnits = <int>[];
      for (var c = 0; c + 1 < nameByteLen; c += 2) {
        final ch = eData.getUint16(c, Endian.little);
        if (ch == 0) break;
        codeUnits.add(ch);
      }
      final name = String.fromCharCodes(codeUnits);
      if (name != 'PowerPoint Document') continue;

      final startSector = eData.getUint32(0x74, Endian.little);
      final streamLen = eData.getUint32(0x78, Endian.little);
      if (streamLen <= 0 || streamLen > _maxStreamBytes) return null;
      if (streamLen < miniCutoff && firstMiniFatSector < _endOfChain) {
        return readMiniChain(startSector, streamLen);
      }
      return readChain(startSector, streamLen);
    }
    return null;
  }

  /// Extracts grouped slide text from binary PowerPoint records.
  static List<List<String>> _extractSlidesText(Uint8List stream) {
    final slidesFromList = <List<String>>[];
    final slidesFromContainers = <List<String>>[];

    void walk(
      int start,
      int end, {
      required bool insideSlideList,
      required bool insideSlideContainer,
      List<String>? currentSlideTexts,
    }) {
      var pos = start;
      while (pos + 8 <= end) {
        final hdr = ByteData.sublistView(stream, pos, pos + 8);
        final verInst = hdr.getUint16(0, Endian.little);
        final recVer = verInst & 0x0F;
        final recType = hdr.getUint16(2, Endian.little);
        final recLen = hdr.getUint32(4, Endian.little);
        pos += 8;
        if (recLen > end - pos) break;
        final childEnd = pos + recLen;

        if (recType == 0x0FF0 && recVer == 0x0F) {
          // SlideListWithText container
          walk(
            pos,
            childEnd,
            insideSlideList: true,
            insideSlideContainer: false,
            currentSlideTexts: null,
          );
        } else if (recType == 0x03EE && recVer == 0x0F) {
          // Individual Slide container
          final bucket = <String>[];
          slidesFromContainers.add(bucket);
          walk(
            pos,
            childEnd,
            insideSlideList: false,
            insideSlideContainer: true,
            currentSlideTexts: bucket,
          );
        } else if (recType == 0x03F3 && insideSlideList) {
          // SlidePersistAtom starts a new slide text bucket inside SlideListWithText
          final bucket = <String>[];
          slidesFromList.add(bucket);
          currentSlideTexts = bucket;
        } else if (recType == 0x0FA0 && recLen >= 2) {
          // TextCharsAtom (UTF-16LE)
          final units = <int>[];
          final view = ByteData.sublistView(stream, pos, childEnd);
          for (var i = 0; i + 1 < recLen; i += 2) {
            final u = view.getUint16(i, Endian.little);
            if (u != 0) units.add(u == 0x000D || u == 0x000B ? 0x000A : u);
          }
          final text = String.fromCharCodes(units).trim();
          if (text.isNotEmpty) {
            if (currentSlideTexts != null) {
              currentSlideTexts.add(text);
            } else if (insideSlideList) {
              final bucket = <String>[text];
              slidesFromList.add(bucket);
              currentSlideTexts = bucket;
            }
          }
        } else if (recType == 0x0FA8 && recLen >= 1) {
          // TextBytesAtom (Latin-1 / ASCII 8-bit)
          final codes = [
            for (var i = pos; i < childEnd; i++)
              stream[i] == 0x0D || stream[i] == 0x0B ? 0x0A : stream[i],
          ];
          final text = String.fromCharCodes(codes).trim();
          if (text.isNotEmpty) {
            if (currentSlideTexts != null) {
              currentSlideTexts.add(text);
            } else if (insideSlideList) {
              final bucket = <String>[text];
              slidesFromList.add(bucket);
              currentSlideTexts = bucket;
            }
          }
        } else if (recVer == 0x0F) {
          walk(
            pos,
            childEnd,
            insideSlideList: insideSlideList,
            insideSlideContainer: insideSlideContainer,
            currentSlideTexts: currentSlideTexts,
          );
        }

        pos = childEnd;
      }
    }

    walk(0, stream.length, insideSlideList: false, insideSlideContainer: false);

    final nonEmptyList = slidesFromList.where((s) => s.isNotEmpty).toList();
    if (nonEmptyList.isNotEmpty) return nonEmptyList;
    return slidesFromContainers.where((s) => s.isNotEmpty).toList();
  }
}
