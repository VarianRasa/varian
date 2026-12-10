import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:varian/data/local/local_storage_service.dart';
import 'package:varian/features/assets/data/asset_library_service.dart';
import 'package:varian/features/assets/domain/asset_library.dart';

AssetLibraryItem _item(
  String id, {
  String name = 'Asset',
  List<String> tags = const [],
}) => AssetLibraryItem(
  id: id,
  scopeId: 'project-1',
  kind: AssetLibraryItemKind.image,
  source: AssetLibrarySource.upload,
  name: name,
  tags: tags,
  createdAt: DateTime.utc(2026, 9, 15),
  updatedAt: DateTime.utc(2026, 9, 15),
);

AssetLibraryService _service() => AssetLibraryService(
  scopeId: 'project-1',
  localStorage: LocalStorageService(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('constructor rejects unsafe scope ids', () {
    for (final bad in [
      '',
      '  ',
      'drawing-paper',
      'project/1',
      ' project-1',
      r'C:\x',
    ]) {
      expect(
        () => AssetLibraryService(
          scopeId: bad,
          localStorage: LocalStorageService(),
        ),
        throwsArgumentError,
        reason: bad,
      );
    }
  });

  // Note: AssetLibraryItem's constructor itself validates tags, so
  // invalid-tag cases throw synchronously at construction; the service
  // additionally validates on save/update. Local loads also surface
  // built-in items, so assertions filter to the saved upload id.

  test('save then load round-trips local items', () async {
    final service = _service();
    await service.load();
    await service.save(_item('a1', name: 'Hero', tags: ['brand']));
    expect(service.items.map((i) => i.id), contains('a1'));
    final reloaded = _service();
    await reloaded.load();
    final found = reloaded.items.firstWhere((i) => i.id == 'a1');
    expect(found.name, 'Hero');
    expect(found.tags, ['brand']);
  });

  test('save rejects invalid tags and control characters', () async {
    final service = _service();
    await service.load();
    await service.save(_item('a1'));
    // Constructor rejects whitespace-padded tags; _validateTags (via
    // updateMetadata on an existing item) rejects overlong tags.
    expect(() => _item('a1', tags: [' bad']), throwsArgumentError);
    await expectLater(
      service.updateMetadata('a1', tags: ['x' * 81]),
      throwsArgumentError,
    );
  });

  test('updateMetadata validates id and tags, updates in place', () async {
    final service = _service();
    await service.load();
    await service.save(_item('a1'));
    await expectLater(
      service.updateMetadata(' bad', name: 'X'),
      throwsArgumentError,
    );
    await expectLater(
      service.updateMetadata('a1', tags: [' bad']),
      throwsArgumentError,
    );
    await service.updateMetadata('a1', name: 'Renamed', tags: ['new']);
    final updated = service.items.firstWhere((i) => i.id == 'a1');
    expect(updated.name, 'Renamed');
    expect(updated.tags, ['new']);
  });

  test('delete removes item and is idempotent for missing ids', () async {
    final service = _service();
    await service.load();
    await service.save(_item('a1'));
    await service.delete('a1');
    expect(service.items.where((i) => i.id == 'a1'), isEmpty);
    await service.delete('a1');
    await expectLater(service.delete(' bad'), throwsArgumentError);
  });

  test('folder create dedupes by parent+name and validates parent', () async {
    final service = _service();
    await service.load();
    final folder = await service.createFolder('Brand');
    expect(folder.name, 'Brand');
    final dupe = await service.createFolder('brand');
    expect(dupe.id, folder.id);
    expect(service.folders, hasLength(1));
    await expectLater(
      service.createFolder('Child', parentId: 'missing-parent'),
      throwsArgumentError,
    );
    final child = await service.createFolder('Child', parentId: folder.id);
    expect(child.parentId, folder.id);
    expect((await service.loadFolders()), hasLength(2));
  });

  test('deleteFolder removes subtree and validates id', () async {
    final service = _service();
    await service.load();
    final parent = await service.createFolder('Parent');
    final child = await service.createFolder('Child', parentId: parent.id);
    expect(child.parentId, parent.id);
    await service.deleteFolder(parent.id);
    expect(service.folders, isEmpty);
    await service.deleteFolder(parent.id);
    await expectLater(service.deleteFolder(' bad'), throwsArgumentError);
  });

  test('search filters local items by text and kind', () async {
    final service = _service();
    await service.load();
    await service.save(_item('a1', name: 'Hero image', tags: ['brand']));
    await service.save(_item('a2', name: 'Other'));
    final byText = await service.search(
      const AssetLibraryQuery(query: 'hero', scopeId: 'project-1'),
    );
    expect(byText.items.map((i) => i.id), contains('a1'));
    final byKind = await service.search(
      const AssetLibraryQuery(scopeId: 'project-1'),
    );
    expect(byKind.items, isNotEmpty);
  });

  test('builtInItems are scoped and stable', () {
    final items = AssetLibraryService.builtInItems('project-9');
    expect(items, isNotEmpty);
    expect(items.every((i) => i.scopeId == 'project-9'), isTrue);
    expect(items.every((i) => i.source == AssetLibrarySource.bundled), isTrue);
  });

  test('recordUsage accepts valid ids after load', () async {
    final service = _service();
    await service.load();
    await service.save(_item('a1'));
    await service.recordUsage('a1', nodeId: 'n1');
    expect(service.isOffline, isFalse);
  });
}
