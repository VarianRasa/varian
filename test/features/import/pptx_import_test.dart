import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/import/import_loss_report.dart';
import 'package:varian/features/import/import_service.dart';

void main() {
  test('imports PPTX slide shapes and text as editable canvas nodes', () {
    final source = Archive()
      ..addFile(
        ArchiveFile.string(
          'ppt/presentation.xml',
          '<p:presentation xmlns:p="p" xmlns:a="a"><p:sldSz cx="12192000" cy="6858000"/></p:presentation>',
        ),
      )
      ..addFile(
        ArchiveFile.string('ppt/slides/slide1.xml', '''
          <p:sld xmlns:p="p" xmlns:a="a">
            <p:cSld>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Title"/></p:nvSpPr>
                <p:spPr>
                  <a:xfrm><a:off x="952500" y="952500"/><a:ext cx="3810000" cy="952500"/></a:xfrm>
                  <a:prstGeom prst="roundRect"/>
                </p:spPr>
                <p:txBody><a:p><a:r><a:t>Editable title</a:t></a:r></a:p></p:txBody>
              </p:sp>
            </p:cSld>
          </p:sld>
          '''),
      );
    final bytes = Uint8List.fromList(ZipEncoder().encode(source));

    final result = ImportService.importFromFileBytes(
      fileName: 'deck.pptx',
      bytes: bytes,
    );

    expect(result.isSuccess, isTrue);
    expect(result.lossReport?.format, ImportSourceFormat.pptx);
    expect(result.nodes.any((node) => node.type == NodeType.frame), isTrue);
    final shape = result.nodes.firstWhere(
      (node) => node.type == NodeType.rectangle,
    );
    expect((shape.payload as ShapePayload).label, 'Editable title');
    expect(shape.parentId, isNotNull);
    expect(result.lossReport?.lossy, isNotEmpty);
  });

  test('falls back to an auditable attachment for invalid PPTX bytes', () {
    final result = ImportService.importFromFileBytes(
      fileName: 'broken.pptx',
      bytes: Uint8List.fromList(utf8.encode('not a zip')),
    );

    expect(result.isSuccess, isTrue);
    expect(result.nodes.single.type, NodeType.fileCard);
    expect(result.lossReport?.format, ImportSourceFormat.file);
    expect(result.lossReport?.lossy, isNotEmpty);
  });

  test('imports PPTX picture relationships as durable image assets', () {
    final source = Archive()
      ..addFile(
        ArchiveFile.string(
          'ppt/presentation.xml',
          '<p:presentation xmlns:p="p" xmlns:a="a"><p:sldSz cx="12192000" cy="6858000"/></p:presentation>',
        ),
      )
      ..addFile(
        ArchiveFile.string('ppt/slides/slide1.xml', '''
          <p:sld xmlns:p="p" xmlns:a="a" xmlns:r="r">
            <p:cSld>
              <p:pic>
                <p:nvPicPr><p:cNvPr id="2" name="Hero image"/><p:cNvPicPr/></p:nvPicPr>
                <p:blipFill><a:blip r:embed="rId1"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>
                <p:spPr>
                  <a:xfrm><a:off x="914400" y="914400"/><a:ext cx="4572000" cy="2286000"/></a:xfrm>
                  <a:prstGeom prst="rect"/>
                </p:spPr>
              </p:pic>
            </p:cSld>
          </p:sld>
          '''),
      )
      ..addFile(
        ArchiveFile.string(
          'ppt/slides/_rels/slide1.xml.rels',
          '<Relationships xmlns="r"><Relationship Id="rId1" Target="../media/image1.png" Type="image"/></Relationships>',
        ),
      )
      ..addFile(ArchiveFile.bytes('ppt/media/image1.png', [1, 2, 3]));
    final bytes = Uint8List.fromList(ZipEncoder().encode(source));

    final result = ImportService.importFromFileBytes(
      fileName: 'image-deck.pptx',
      bytes: bytes,
    );

    expect(result.isSuccess, isTrue);
    expect(result.assets.items, hasLength(1));
    final image = result.nodes.firstWhere(
      (node) => node.type == NodeType.image,
    );
    final payload = image.payload as ImagePayload;
    final asset = result.assets[payload.assetId!];
    expect(asset, isNotNull);
    expect(asset!.mimeType, 'image/png');
    expect(asset.durableReference, isNull);
    expect(result.transientAssetBytes[asset.id], [1, 2, 3]);
    expect(image.x, 176);
    expect(image.y, 176);
    expect(image.width, 480);
    expect(image.height, 240);
  });

  test('preserves PPTX rotation, stroke width, and label text style', () {
    final source = Archive()
      ..addFile(
        ArchiveFile.string(
          'ppt/presentation.xml',
          '<p:presentation xmlns:p="p" xmlns:a="a"><p:sldSz cx="12192000" cy="6858000"/></p:presentation>',
        ),
      )
      ..addFile(
        ArchiveFile.string('ppt/slides/slide1.xml', '''
          <p:sld xmlns:p="p" xmlns:a="a">
            <p:cSld>
              <p:sp>
                <p:nvSpPr><p:cNvPr id="2" name="Styled shape"/></p:nvSpPr>
                <p:spPr>
                  <a:xfrm rot="900000"><a:off x="952500" y="952500"/><a:ext cx="3810000" cy="952500"/></a:xfrm>
                  <a:prstGeom prst="roundRect"/>
                  <a:solidFill><a:srgbClr val="112233"/></a:solidFill>
                  <a:ln w="12700"><a:solidFill><a:srgbClr val="00AAFF"/></a:solidFill></a:ln>
                </p:spPr>
                <p:txBody><a:p><a:r><a:rPr sz="1800"><a:solidFill><a:srgbClr val="00FF00"/></a:solidFill></a:rPr><a:t>Styled title</a:t></a:r></a:p></p:txBody>
              </p:sp>
            </p:cSld>
          </p:sld>
          '''),
      );
    final bytes = Uint8List.fromList(ZipEncoder().encode(source));

    final result = ImportService.importFromFileBytes(
      fileName: 'styled-deck.pptx',
      bytes: bytes,
    );

    expect(result.isSuccess, isTrue);
    final shape = result.nodes.firstWhere(
      (node) => node.type == NodeType.rectangle,
    );
    final payload = shape.payload as ShapePayload;
    expect(shape.rotation, closeTo(15 * math.pi / 180, 0.0000001));
    expect(payload.strokeWidth, closeTo(1.3333333333333333, 0.0000001));
    expect(payload.label, 'Styled title');
    expect(payload.labelColor, const Color(0xFF00FF00));
    expect(payload.labelFontSize, closeTo(24, 0.0000001));
  });

  test(
    'imports PPTX text boxes, background color, transition, speaker notes, and arrow connectors cleanly',
    () {
      final source = Archive()
        ..addFile(
          ArchiveFile.string(
            'ppt/presentation.xml',
            '<p:presentation xmlns:p="p" xmlns:a="a"><p:sldSz cx="12192000" cy="6858000"/></p:presentation>',
          ),
        )
        ..addFile(
          ArchiveFile.string(
            'ppt/slides/_rels/slide1.xml.rels',
            '<Relationships xmlns="r"><Relationship Id="rIdNotes" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/notesSlide" Target="../notesSlides/notesSlide1.xml"/></Relationships>',
          ),
        )
        ..addFile(
          ArchiveFile.string('ppt/notesSlides/notesSlide1.xml', '''
            <p:notes xmlns:p="p" xmlns:a="a">
              <p:cSld><p:spTree>
                <p:sp><p:txBody><a:p><a:r><a:t>Keep pacing crisp on slide 1.</a:t></a:r></a:p></p:txBody></p:sp>
              </p:spTree></p:cSld>
            </p:notes>
          '''),
        )
        ..addFile(
          ArchiveFile.string('ppt/slides/slide1.xml', '''
            <p:sld xmlns:p="p" xmlns:a="a">
              <p:cSld>
                <p:bg><p:bgPr><a:solidFill><a:srgbClr val="0F172A"/></a:solidFill></p:bgPr></p:bg>
                <p:spTree>
                  <p:sp>
                    <p:nvSpPr><p:cNvPr id="2" name="Heading"/><p:cNvSpPr txBox="1"/></p:nvSpPr>
                    <p:spPr>
                      <a:xfrm><a:off x="914400" y="914400"/><a:ext cx="4572000" cy="685800"/></a:xfrm>
                      <a:prstGeom prst="rect"/>
                      <a:noFill/>
                    </p:spPr>
                    <p:txBody><a:p><a:pPr algn="ctr"/><a:r><a:rPr sz="2400" b="1"><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill></a:rPr><a:t>Editable Hero Text</a:t></a:r></a:p></p:txBody>
                  </p:sp>
                  <p:cxnSp>
                    <p:nvCxnSpPr><p:cNvPr id="3" name="Connector"/></p:nvCxnSpPr>
                    <p:spPr>
                      <a:xfrm><a:off x="914400" y="1828800"/><a:ext cx="1828800" cy="0"/></a:xfrm>
                      <a:ln w="25400"><a:solidFill><a:srgbClr val="38BDF8"/></a:solidFill><a:tailEnd type="triangle"/></a:ln>
                    </p:spPr>
                  </p:cxnSp>
                </p:spTree>
              </p:cSld>
              <p:transition><p:fade/></p:transition>
            </p:sld>
          '''),
        );
      final bytes = Uint8List.fromList(ZipEncoder().encode(source));

      final result = ImportService.importFromFileBytes(
        fileName: 'rich-deck.pptx',
        bytes: bytes,
      );

      expect(result.isSuccess, isTrue);
      final frame = result.nodes.firstWhere((n) => n.type == NodeType.frame);
      final framePayload = frame.payload as FramePayload;
      expect(framePayload.background, const Color(0xFF0F172A));
      expect(framePayload.deckTransition, DeckSlideTransition.fade);
      expect(framePayload.speakerNotes, 'Keep pacing crisp on slide 1.');

      final textNode = result.nodes.firstWhere((n) => n.type == NodeType.text);
      final textPayload = textNode.payload as TextPayload;
      expect(textPayload.text, 'Editable Hero Text');
      expect(textPayload.fontWeight, FontWeight.w700);
      expect(textPayload.textAlign, TextAlign.center);
      expect(textPayload.color, const Color(0xFFFFFFFF));

      final arrowNode = result.nodes.firstWhere(
        (n) => n.type == NodeType.arrow,
      );
      expect(
        (arrowNode.payload as ShapePayload).stroke,
        const Color(0xFF38BDF8),
      );
    },
  );

  test(
    'imports legacy binary OLE2 .ppt file via ImportService into editable slide frames & text nodes',
    () {
      final pptBytes = _buildSyntheticLegacyPpt([
        ['Q4 Strategy Review', 'Revenue grew 42% YoY across core tiers.'],
        ['Next Quarter Goals', 'Ship mobile studio & faster export.'],
      ]);

      final result = ImportService.importFromFileBytes(
        fileName: 'legacy-deck.ppt',
        bytes: pptBytes,
      );

      expect(result.isSuccess, isTrue);
      expect(result.lossReport?.format, ImportSourceFormat.pptx);
      final frames = result.nodes
          .where((n) => n.type == NodeType.frame)
          .toList();
      expect(frames, hasLength(2));
      final texts = result.nodes
          .where((n) => n.type == NodeType.text)
          .map((n) => (n.payload as TextPayload).text)
          .toList();
      expect(texts, contains('Q4 Strategy Review'));
      expect(texts, contains('Next Quarter Goals'));
    },
  );
}

Uint8List _buildSyntheticLegacyPpt(List<List<String>> slides) {
  // Build PowerPoint Document binary record stream:
  // SlideListWithText (0x0FF0, ver=0xF) -> [SlidePersistAtom (0x03F3), TextCharsAtom (0x0FA0)...]
  final listContent = BytesBuilder(copy: false);
  for (var s = 0; s < slides.length; s++) {
    // SlidePersistAtom (recVer=0, recType=0x03F3, recLen=20)
    final persistHdr = ByteData(28)
      ..setUint16(0, 0x0000, Endian.little)
      ..setUint16(2, 0x03F3, Endian.little)
      ..setUint32(4, 20, Endian.little);
    listContent.add(persistHdr.buffer.asUint8List());
    for (final text in slides[s]) {
      final units = text.codeUnits;
      final atomBytes = ByteData(8 + units.length * 2)
        ..setUint16(0, 0x0000, Endian.little)
        ..setUint16(2, 0x0FA0, Endian.little)
        ..setUint32(4, units.length * 2, Endian.little);
      for (var i = 0; i < units.length; i++) {
        atomBytes.setUint16(8 + i * 2, units[i], Endian.little);
      }
      listContent.add(atomBytes.buffer.asUint8List());
    }
  }
  final listPayload = listContent.takeBytes();
  final streamBuilder = BytesBuilder(copy: false);
  final containerHdr = ByteData(8)
    ..setUint16(0, 0x000F, Endian.little)
    ..setUint16(2, 0x0FF0, Endian.little)
    ..setUint32(4, listPayload.length, Endian.little);
  streamBuilder.add(containerHdr.buffer.asUint8List());
  streamBuilder.add(listPayload);
  final pptDocStream = streamBuilder.takeBytes();

  // Pack minimal valid OLE2 Compound Binary File (512-byte sectors):
  // Sector 0 = FAT, Sector 1 = Directory, Sector 2..N = PowerPoint Document stream.
  const sectorSize = 512;
  final streamSectors = (pptDocStream.length + sectorSize - 1) ~/ sectorSize;
  // Pad to >= 4096 bytes so stream reads from regular FAT (not mini-stream).
  final paddedStreamSectors = math.max(8, streamSectors);
  final totalSectors = 2 + paddedStreamSectors;
  final file = Uint8List(512 + totalSectors * sectorSize);
  final hdr = ByteData.sublistView(file, 0, 512);
  // OLE2 Signature D0 CF 11 E0 A1 B1 1A E1
  const sig = [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1];
  for (var i = 0; i < 8; i++) {
    file[i] = sig[i];
  }
  hdr.setUint16(0x18, 0x003E, Endian.little); // Minor version
  hdr.setUint16(0x1A, 0x0003, Endian.little); // Major v3
  hdr.setUint16(0x1C, 0xFFFE, Endian.little); // Little endian BOM
  hdr.setUint16(0x1E, 9, Endian.little); // 512-byte sectors
  hdr.setUint16(0x20, 6, Endian.little); // 64-byte mini sectors
  hdr.setUint32(0x2C, 1, Endian.little); // 1 FAT sector
  hdr.setUint32(0x30, 1, Endian.little); // First Directory sector = 1
  hdr.setUint32(0x38, 4096, Endian.little); // Mini stream cutoff = 4096
  hdr.setUint32(0x3C, 0xFFFFFFFE, Endian.little); // No MiniFAT
  hdr.setUint32(0x44, 0xFFFFFFFE, Endian.little); // No DIFAT chain
  hdr.setUint32(0x4C, 0, Endian.little); // DIFAT[0] = sector 0
  for (var i = 1; i < 109; i++) {
    hdr.setUint32(0x4C + i * 4, 0xFFFFFFFF, Endian.little);
  }

  // Sector 0: FAT
  final fat = ByteData.sublistView(file, 512, 512 + sectorSize);
  fat.setUint32(0 * 4, 0xFFFFFFFD, Endian.little); // FAT sector marker
  fat.setUint32(1 * 4, 0xFFFFFFFE, Endian.little); // Directory chain end
  for (var s = 0; s < paddedStreamSectors; s++) {
    final secIdx = 2 + s;
    final nextSec = s == paddedStreamSectors - 1 ? 0xFFFFFFFE : secIdx + 1;
    fat.setUint32(secIdx * 4, nextSec, Endian.little);
  }

  // Sector 1: Directory (Entry 0 = Root, Entry 1 = PowerPoint Document)
  void writeDirEntry(
    int entryIdx,
    String name,
    int objType,
    int startSec,
    int size,
  ) {
    final base = 512 + sectorSize + entryIdx * 128;
    final d = ByteData.sublistView(file, base, base + 128);
    for (var i = 0; i < name.length; i++) {
      d.setUint16(i * 2, name.codeUnitAt(i), Endian.little);
    }
    d.setUint16(0x40, (name.length + 1) * 2, Endian.little);
    file[base + 0x42] = objType;
    d.setUint32(0x44, 0xFFFFFFFF, Endian.little);
    d.setUint32(0x48, 0xFFFFFFFF, Endian.little);
    d.setUint32(0x4C, entryIdx == 0 ? 1 : 0xFFFFFFFF, Endian.little);
    d.setUint32(0x74, startSec, Endian.little);
    d.setUint32(0x78, size, Endian.little);
  }

  writeDirEntry(0, 'Root Entry', 5, 0xFFFFFFFE, 0);
  writeDirEntry(1, 'PowerPoint Document', 2, 2, pptDocStream.length);

  // Sector 2..: Stream payload
  file.setRange(
    512 + 2 * sectorSize,
    512 + 2 * sectorSize + pptDocStream.length,
    pptDocStream,
  );
  return file;
}
