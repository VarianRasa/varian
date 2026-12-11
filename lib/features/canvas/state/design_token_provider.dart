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
}
