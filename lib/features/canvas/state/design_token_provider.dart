import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/models/design_tokens.dart';
import '../../../domain/models/stacki_style.dart' show stackiSafeSelectorText;

final designTokenSetProvider =
    StateNotifierProvider<DesignTokenSetNotifier, DesignTokenSet>(
      (ref) => DesignTokenSetNotifier(),
    );

class DesignTokenSetNotifier extends StateNotifier<DesignTokenSet> {
  DesignTokenSetNotifier() : super(const DesignTokenSet());

  void setSet(DesignTokenSet next) => state = next;

  void upsert(DesignToken token) => state = state.upsert(token);

  void remove(String tokenId) => state = state.remove(tokenId);

  void clear() => state = const DesignTokenSet();

  // Project Stacki config delegation (batch 9 completion):
  // stylesheet variables / selector keep-list / breakpoint
  // overrides live in the token set's stackiProject slot so
  // document + token sync carry them together.

  /// Imports `:root { --x: v }` variables from stylesheet [css].
  void importStylesheetVariables(String css) {
    state = state.withStackiProject(
      state.stackiProject.importStylesheetVariables(css),
    );
  }

  /// Adds [selector] to the keep-list (no-op when already kept).
  ///
  /// Security review (merge, batch 4): the value passes the same
  /// allowlist sanitizer as stored selectors
  /// ([stackiSafeSelectorText]) before it can enter the persisted
  /// keep-list — the registry panel derives values from node styles,
  /// which are already sanitized at restore, but defense in depth
  /// keeps this write path total even for direct callers.
  void keepSelector(String selector) {
    final t = stackiSafeSelectorText(selector.trim());
    if (t == null || t.isEmpty || t.length > 256) return;
    if (state.stackiProject.keepsSelector(t)) return;
    if (state.stackiProject.selectorKeepList.length >= 256) return;
    state = state.withStackiProject(
      state.stackiProject.copyWith(
        selectorKeepList: [...state.stackiProject.selectorKeepList, t],
      ),
    );
  }

  /// Removes [selector] from the keep-list.
  void unkeepSelector(String selector) {
    final t = stackiSafeSelectorText(selector.trim()) ?? selector.trim();
    if (t.isEmpty || !state.stackiProject.keepsSelector(t)) return;
    state = state.withStackiProject(
      state.stackiProject.copyWith(
        selectorKeepList: [
          for (final s in state.stackiProject.selectorKeepList)
            if (s != t) s,
        ],
      ),
    );
  }

  /// Upserts a breakpoint config entry by key (replace-in-place
  /// keeps list order stable for the context bar).
  void upsertBreakpointConfig(StackiBreakpointConfigEntry entry) {
    final list = [...state.stackiProject.breakpointOverrides];
    final idx = list.indexWhere((e) => e.key == entry.key);
    if (idx >= 0) {
      list[idx] = entry;
    } else {
      list.add(entry);
    }
    state = state.withStackiProject(
      state.stackiProject.copyWith(breakpointOverrides: list),
    );
  }

  /// Sets the active variable mode while preserving collections and project config.
  void setActiveMode(String mode) {
    final trimmed = mode.trim();
    if (trimmed.isEmpty || trimmed == state.activeMode) return;
    state = state.copyWith(activeMode: trimmed);
  }

  /// Upserts a variable collection by id, keeping collections ordered by [order].
  void upsertCollection(DesignTokenCollection collection) {
    final list = [...state.collections];
    final idx = list.indexWhere((c) => c.id == collection.id);
    if (idx >= 0) {
      list[idx] = collection;
    } else {
      list.add(collection);
    }
    list.sort((a, b) => a.order.compareTo(b.order));
    state = state.copyWith(
      collections: List<DesignTokenCollection>.unmodifiable(list),
    );
  }

  /// Removes a collection by id and reassigns its tokens to `'default'`.
  void removeCollection(String collectionId) {
    final nextCollections = [
      for (final c in state.collections)
        if (c.id != collectionId) c,
    ];
    if (nextCollections.length == state.collections.length) return;
    var entriesChanged = false;
    final nextEntries = <String, DesignToken>{};
    for (final entry in state.entries.entries) {
      if (entry.value.collectionId == collectionId) {
        nextEntries[entry.key] = entry.value.copyWith(collectionId: 'default');
        entriesChanged = true;
      } else {
        nextEntries[entry.key] = entry.value;
      }
    }
    state = state.copyWith(
      collections: List<DesignTokenCollection>.unmodifiable(nextCollections),
      entries: entriesChanged ? nextEntries : state.entries,
    );
  }

  /// Reorders collections according to [orderedIds] and updates each [order].
  void reorderCollections(List<String> orderedIds) {
    if (state.collections.isEmpty) return;
    final byId = {for (final c in state.collections) c.id: c};
    final reordered = <DesignTokenCollection>[];
    final seen = <String>{};
    for (final id in orderedIds) {
      final col = byId[id];
      if (col == null || !seen.add(id)) continue;
      reordered.add(col.copyWith(order: reordered.length));
    }
    for (final col in state.collections) {
      if (seen.add(col.id)) {
        reordered.add(col.copyWith(order: reordered.length));
      }
    }
    state = state.copyWith(
      collections: List<DesignTokenCollection>.unmodifiable(reordered),
    );
  }

  /// Upserts a project custom font entry, deduplicating by `(family.toLowerCase(), weight, style)`.
  void upsertCustomFont(StackiCustomFont font) {
    final safeFamily = StackiCustomFont.sanitizeFamily(font.family);
    final safeUrl = StackiCustomFont.sanitizeSourceUrl(font.sourceUrl);
    final safeWeight = StackiCustomFont.sanitizeWeight(font.weight);
    final safeStyle = StackiCustomFont.sanitizeStyle(font.style);
    final safeFormat = StackiCustomFont.sanitizeFormat(font.format);
    if (safeFamily == null ||
        safeUrl == null ||
        safeWeight == null ||
        safeStyle == null ||
        safeFormat == null) {
      return;
    }
    final normalized = StackiCustomFont(
      family: safeFamily,
      sourceUrl: safeUrl,
      weight: safeWeight,
      style: safeStyle,
      format: safeFormat,
    );
    final list = [...state.stackiProject.customFonts];
    final idx = list.indexWhere(
      (f) =>
          f.family.toLowerCase() == safeFamily.toLowerCase() &&
          f.weight == safeWeight &&
          f.style == safeStyle,
    );
    if (idx >= 0) {
      list[idx] = normalized;
    } else {
      if (list.length >= 64) return;
      list.add(normalized);
    }
    state = state.withStackiProject(
      state.stackiProject.copyWith(
        customFonts: List<StackiCustomFont>.unmodifiable(list),
      ),
    );
  }

  /// Removes a project custom font matching `(family, weight, style)`.
  void removeCustomFont(String family, String weight, String style) {
    final normFamily = family.trim().toLowerCase();
    final normWeight = weight.trim().toLowerCase();
    final normStyle = style.trim().toLowerCase();
    final current = state.stackiProject.customFonts;
    final next = [
      for (final f in current)
        if (!(f.family.toLowerCase() == normFamily &&
            f.weight.toLowerCase() == normWeight &&
            f.style.toLowerCase() == normStyle))
          f,
    ];
    if (next.length == current.length) return;
    state = state.withStackiProject(
      state.stackiProject.copyWith(
        customFonts: List<StackiCustomFont>.unmodifiable(next),
      ),
    );
  }
}
