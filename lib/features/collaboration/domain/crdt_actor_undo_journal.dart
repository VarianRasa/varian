import 'crdt_primitives.dart';

/// Result of executing a local per-actor CRDT undo or redo transaction.
class CrdtUndoResult {
  final List<CrdtOperation> operations;
  final List<String> skippedConflictTargets;

  const CrdtUndoResult({
    this.operations = const [],
    this.skippedConflictTargets = const [],
  });

  bool get hadConflicts => skippedConflictTargets.isNotEmpty;

  bool get hasChanges => operations.isNotEmpty;

  String? get conflictNotice => hadConflicts
      ? 'Skipped reverting ${skippedConflictTargets.length} '
            '${skippedConflictTargets.length == 1 ? 'target' : 'targets'} '
            'updated by a collaborator: ${skippedConflictTargets.join(', ')}.'
      : null;
}

/// Entity/register category tracked by [CrdtActorUndoJournal].
enum CrdtUndoTargetKind {
  node,
  nodeField,
  text,
  edge,
  token,
  tokenCollection,
  tokenMeta,
  metadata,
  navigation,
}

/// One reversible local mutation captured with its prior state, new state, and
/// winning Lamport dot(s) for remote-conflict detection on undo/redo.
class CrdtUndoEntry {
  final CrdtUndoTargetKind kind;
  final String targetId;
  final String? field;
  final bool beforeExists;
  final Object? beforeValue;
  final bool afterExists;
  final Object? afterValue;
  final CrdtDot lastAppliedDot;
  final Set<String> textAtomDotsAfter;

  const CrdtUndoEntry({
    required this.kind,
    required this.targetId,
    this.field,
    required this.beforeExists,
    required this.beforeValue,
    required this.afterExists,
    required this.afterValue,
    required this.lastAppliedDot,
    this.textAtomDotsAfter = const {},
  });

  String get identityKey => '${kind.name}|$targetId|${field ?? ''}';

  String get conflictLabel => switch (kind) {
    CrdtUndoTargetKind.node => targetId,
    CrdtUndoTargetKind.nodeField => '$targetId.${field ?? ''}',
    CrdtUndoTargetKind.text => '$targetId.${field ?? ''}',
    CrdtUndoTargetKind.edge => 'edge:$targetId',
    CrdtUndoTargetKind.token => 'token:$targetId',
    CrdtUndoTargetKind.tokenCollection => 'tokenCollection:$targetId',
    CrdtUndoTargetKind.tokenMeta => 'tokenMeta.${field ?? targetId}',
    CrdtUndoTargetKind.metadata => 'metadata.$targetId',
    CrdtUndoTargetKind.navigation => 'navigation.$targetId',
  };

  CrdtUndoEntry withNextApplication({
    required CrdtDot dot,
    Set<String>? textAtomDotsAfter,
  }) => CrdtUndoEntry(
    kind: kind,
    targetId: targetId,
    field: field,
    beforeExists: beforeExists,
    beforeValue: beforeValue,
    afterExists: afterExists,
    afterValue: afterValue,
    lastAppliedDot: dot,
    textAtomDotsAfter: textAtomDotsAfter ?? this.textAtomDotsAfter,
  );

  CrdtUndoEntry coalesceWith(CrdtUndoEntry newer) => CrdtUndoEntry(
    kind: kind,
    targetId: targetId,
    field: field,
    beforeExists: beforeExists,
    beforeValue: beforeValue,
    afterExists: newer.afterExists,
    afterValue: newer.afterValue,
    lastAppliedDot: newer.lastAppliedDot,
    textAtomDotsAfter: newer.textAtomDotsAfter,
  );
}

/// Atomic group of local changes undone or redone together.
class CrdtUndoTransaction {
  final List<CrdtUndoEntry> entries;

  CrdtUndoTransaction(Iterable<CrdtUndoEntry> entries)
    : entries = List<CrdtUndoEntry>.unmodifiable(entries);

  bool get isEmpty => entries.isEmpty;
}

/// Bounded per-actor undo/redo journal used inside `CrdtDocumentSession`.
///
/// Tracks only the local actor's reversible mutations so `undoLocal()` and
/// `redoLocal()` emit compensating CRDT operations without clobbering
/// collaborators' independent or newer edits.
class CrdtActorUndoJournal {
  static const int defaultMaxTransactions = 100;

  final int maxTransactions;
  final List<CrdtUndoTransaction> _undoStack = [];
  final List<CrdtUndoTransaction> _redoStack = [];
  List<CrdtUndoEntry>? _openGroup;
  int _groupDepth = 0;

  CrdtActorUndoJournal({this.maxTransactions = defaultMaxTransactions})
    : assert(maxTransactions > 0);

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  int get undoCount => _undoStack.length;
  int get redoCount => _redoStack.length;
  bool get isGrouping => _groupDepth > 0;

  void beginGroup() {
    if (_groupDepth == 0) {
      _openGroup = <CrdtUndoEntry>[];
    }
    _groupDepth++;
  }

  void endGroup() {
    if (_groupDepth == 0) return;
    _groupDepth--;
    if (_groupDepth > 0) return;
    final group = _openGroup;
    _openGroup = null;
    if (group == null || group.isEmpty) return;
    _pushUndoTransaction(CrdtUndoTransaction(group));
  }

  void record(CrdtUndoEntry entry) {
    if (_groupDepth > 0) {
      final group = _openGroup!;
      final existingIndex = group.indexWhere(
        (candidate) => candidate.identityKey == entry.identityKey,
      );
      if (existingIndex >= 0) {
        group[existingIndex] = group[existingIndex].coalesceWith(entry);
      } else {
        group.add(entry);
      }
      return;
    }
    _pushUndoTransaction(CrdtUndoTransaction([entry]));
  }

  CrdtUndoTransaction? popUndo() {
    if (_undoStack.isEmpty) return null;
    return _undoStack.removeLast();
  }

  void pushRedo(CrdtUndoTransaction transaction) {
    if (transaction.isEmpty) return;
    _redoStack.add(transaction);
    while (_redoStack.length > maxTransactions) {
      _redoStack.removeAt(0);
    }
  }

  CrdtUndoTransaction? popRedo() {
    if (_redoStack.isEmpty) return null;
    return _redoStack.removeLast();
  }

  void pushUndoFromRedo(CrdtUndoTransaction transaction) {
    if (transaction.isEmpty) return;
    _undoStack.add(transaction);
    while (_undoStack.length > maxTransactions) {
      _undoStack.removeAt(0);
    }
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    _openGroup = null;
    _groupDepth = 0;
  }

  void _pushUndoTransaction(CrdtUndoTransaction transaction) {
    if (transaction.isEmpty) return;
    _redoStack.clear();
    _undoStack.add(transaction);
    while (_undoStack.length > maxTransactions) {
      _undoStack.removeAt(0);
    }
  }
}
