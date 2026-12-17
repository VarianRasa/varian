import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:varian/features/notes/domain/workspace_note_attachments.dart';

void main() {
  test('detects approved binary signatures and general file formats', () {
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
      ),
      WorkspaceNoteAttachmentType.png,
    );
    expect(
      detectWorkspaceNoteAttachmentType(Uint8List.fromList([255, 216, 255, 0])),
      WorkspaceNoteAttachmentType.jpeg,
    );
    expect(
      detectWorkspaceNoteAttachmentType(Uint8List.fromList('GIF89a'.codeUnits)),
      WorkspaceNoteAttachmentType.gif,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList([
          ...'RIFF'.codeUnits,
          0,
          0,
          0,
          0,
          ...'WEBP'.codeUnits,
        ]),
      ),
      WorkspaceNoteAttachmentType.webp,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList('%PDF-1.7'.codeUnits),
      ),
      WorkspaceNoteAttachmentType.pdf,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList('<svg/>'.codeUnits),
        fileName: 'icon.svg',
      ),
      WorkspaceNoteAttachmentType.svg,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList(utf8.encode('{"hello":true}')),
        fileName: 'config.json',
      ),
      WorkspaceNoteAttachmentType.json,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList([80, 75, 3, 4, 20, 0, 0, 0]),
        fileName: 'report.docx',
      ),
      WorkspaceNoteAttachmentType.docx,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList([0, 159, 146, 150, 254, 1]),
        fileName: 'model.bin',
      ),
      WorkspaceNoteAttachmentType.binary,
    );
  });

  test('rejects corrupted, mismatched, and empty payloads', () {
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList([137, 80, 78, 71, 0, 0, 0, 0]),
      ),
      isNull,
    );
    expect(
      detectWorkspaceNoteAttachmentType(
        Uint8List.fromList('<svg/>'.codeUnits),
        fileName: 'fake.png',
      ),
      isNull,
    );
    expect(detectWorkspaceNoteAttachmentType(Uint8List(0)), isNull);
  });

  test('rejects files larger than 25 MiB before signature inspection', () {
    final bytes = Uint8List(25 * 1024 * 1024 + 1)
      ..setRange(0, 8, [137, 80, 78, 71, 13, 10, 26, 10]);

    expect(detectWorkspaceNoteAttachmentType(bytes), isNull);
  });
}
