# Canvas Inline Card Edit and Resize Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Keep To-do List, Table Matrix, Column Card, and Nested Board inline editors open through resize, and commit edits only on Save.

**Architecture:** `CanvasEditorSurface` remains the owner of inline edit state and canvas geometry. Embedded editors keep payload drafts locally, fit the existing node bounds, and scroll content that does not fit. Save commits the current payload and bounds; Cancel restores the original node.

**Tech Stack:** Flutter, Dart, Riverpod, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-05-canvas-inline-card-edit-resize-design.md`

## Global Constraints

- Keep each card's current canvas dimensions when edit mode starts.
- Make editor content scroll within the card when it does not fit.
- Selection changes and resize gestures must not close the editor or discard its draft.
- Save commits the payload and final card bounds, then exits edit mode.
- Cancel discards the draft, restores the starting bounds, and exits.
- Do not change standalone editor dialogs or collaboration permissions.
- Add no dependencies.

## Review Focus

- Resize handles overlap the inline editor; integration tests must resize every node type while its editor remains visible.
- Small default bounds can hide Save or Cancel; layout tests must find both actions and confirm no overflow at `200×160`, `280×130`, `220×240`, and `250×160`.
- Resizing after editing must preserve the draft; test field edits before the resize gesture.
- Cancel after a resize must restore original payload and bounds; assert both from `documentNodesProvider`.
- Nested Board's Open Workspace action must save its draft before transitioning; test the resulting node payload.

---

### Task 1: Preserve Inline Editing During Canvas Resize

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Test: `test/features/canvas/inline_card_edit_resize_test.dart`
- Modify: `test/features/nested_board/nested_board_editor_test.dart`

**Interfaces:**
- Consumes: Existing `_editingNodeId`, `_inlineEditOriginalNode`, `_buildInlineEditor`, and `CanvasHitTester.hitTestHandle`.
- Produces: Save, Cancel, and Nested Board's save-before-open transition remain the only inline edit completion paths; resize gestures update active node bounds without disposing the editor.

- [ ] **Step 1: Write a failing canvas interaction test**

Add a `CanvasEditorSurface` widget test for the To-do List as the minimal reproducer. Verify the pointer maps to its bottom-right resize handle, resize it, and assert the editor remains mounted. Add Table, Column, and Nested Board resize coverage after their fixed-size layouts are corrected in Task 3.

- [ ] **Step 2: Run the focused test and confirm it fails**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: FAIL because the select-tool pan start currently calls `_finishCardEditOverlay`.

- [ ] **Step 3: Keep resize hit targets available**

Remove the unconditional edit finish from `_handlePanStart`. Adjust the inline editor layer only as needed so the selected card's resize handles remain reachable while editor controls still receive input.

- [ ] **Step 4: Verify resize retains editor state**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: PASS; resize changes To-do bounds without closing its editor.

### Task 2: Make Embedded Column Card Save Explicit

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/column_card_editor_modal.dart`
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Test: `test/features/canvas/inline_card_edit_resize_test.dart`

**Interfaces:**
- Consumes: Existing `ColumnCardEditorModal.onUpdate`, `.embedded`, and `.onCancel`.
- Produces: In embedded mode, `_syncChanges` updates the local draft only; Save calls `onUpdate` once with the complete node, and Cancel calls `onCancel`. Standalone modal updates remain unchanged.

- [ ] **Step 1: Add failing Save/Cancel coverage**

Assert that changing the column title or card list, then resizing, leaves the editor open and does not update the provider before Save. Assert Save commits the payload and Cancel restores the original payload and bounds.

- [ ] **Step 2: Run the focused test and confirm it fails**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: FAIL because embedded `onUpdate` currently calls `_finishCardInlineEdit` on every change and embedded mode has no overall Save action.

- [ ] **Step 3: Add embedded draft actions**

Keep `_syncChanges` local when `embedded` is true. Add embedded Save and Cancel actions; make the header close action use `onCancel` instead of popping the canvas route. Preserve standalone behavior.

- [ ] **Step 4: Verify embedded column draft behavior**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: PASS for embedded Save/Cancel and draft retention.

Run: `flutter test --no-pub test/features/canvas/column_card_editor_responsive_test.dart`
Expected: The existing `card accent options keep 44px targets and save the selected color` test remains at its baseline failure because its swatch is outside the `800×600` test viewport; the other tests pass. Do not change standalone editor sizing in this task.

### Task 3: Fit Editor Content to Existing Card Bounds

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Modify: `lib/features/canvas/presentation/widgets/table_matrix_editor_modal.dart`
- Modify: `lib/features/canvas/presentation/widgets/todo_list_inline_editor.dart` only if its fixed-size tests expose inaccessible controls
- Modify: `lib/features/canvas/presentation/widgets/column_card_editor_modal.dart`
- Test: `test/features/canvas/inline_card_edit_resize_test.dart`
- Modify: `test/features/nested_board/nested_board_editor_test.dart`

**Interfaces:**
- Consumes: Existing `embedded` flags and current inline editor bounds from `_buildInlineEditor`.
- Produces: Each embedded editor keeps the node's current width and height; content that exceeds those bounds remains reachable by scrolling. Table edit start no longer changes node dimensions.

- [ ] **Step 1: Add fixed-size layout tests**

At the four default node sizes (`200×160`, `280×130`, `220×240`, `250×160`), assert no render exception, Save and Cancel remain reachable, and table edit start does not alter node bounds.

Also add resize coverage for Table Matrix, Column Card, and Nested Board at those fixed bounds; assert each editor remains mounted after its card bounds change.

Verify the nested Kanban Add Card action at a `420×900` viewport with a `260×220` card; assert no horizontal overflow and that Add Card remains visible.

Send a mouse-wheel scroll through the Nested Board settings editor and assert no Scrollbar controller exception occurs.

- [ ] **Step 2: Run the focused tests and confirm failures**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: FAIL for any editor that clips controls, overflows, changes node size on entry, or reports a Scrollbar controller error.

- [ ] **Step 3: Make embedded content scrollable**

Keep action controls reachable at the fixed card bounds. Make embedded content scroll without changing standalone dialog layouts. Give embedded Column Card a `360px` minimum content width inside horizontal scroll so card controls do not overflow when canvas zoom makes the fixed node viewport narrower. Give Nested Board's scrollbar and `SingleChildScrollView` the same owned `ScrollController`, disposed with the editor. Keep the canvas node bounds unchanged.

- [ ] **Step 4: Verify fixed-size layouts**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Run: `flutter test --no-pub test/features/todo/todo_list_inline_editor_test.dart`
Run: `flutter test --no-pub test/features/table/table_matrix_editor_test.dart`
Expected: PASS with unchanged card bounds and no render exceptions.

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart --name 'Nested Board editor scroll works with a mouse wheel'`
Expected: PASS without a Scrollbar controller exception.

Run: `flutter test --no-pub test/features/nested_board/nested_board_editor_test.dart --name 'nested Kanban Add Card stays visible on narrow screens'`
Expected: PASS with no horizontal overflow and Add Card inside the viewport.

Run: `flutter test --no-pub test/features/canvas/column_card_editor_responsive_test.dart`
Expected: The existing `card accent options keep 44px targets and save the selected color` test remains at its baseline failure; the other tests pass. Do not change standalone editor sizing.

### Task 4: Verify Save/Cancel and Nested Board Workspace Handoff

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
- Test: `test/features/canvas/inline_card_edit_resize_test.dart`
- Modify: `test/features/nested_board/nested_board_editor_test.dart`

**Interfaces:**
- Consumes: `NestedBoardMetadataInlineEditor.onSave` and `.onOpenWorkspace`.
- Produces: Open Workspace commits the current metadata draft before opening the nested board editor.

- [ ] **Step 1: Add failing Save/Cancel and Open Workspace tests**

For each editor, change content and resize the card. Assert Save retains both, and Cancel restores the original payload and bounds. For Nested Board, change its name, tap Open Workspace, and assert the provider contains the new name before the nested editor opens.

Update the existing Nested Board To-do and Kanban tests to use their inline editors and press Save before asserting changes are persisted.

- [ ] **Step 2: Run the focused test and confirm it fails**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: FAIL because Open Workspace closes the inline editor without saving its local metadata draft. Save/Cancel lifecycle tests for the other card types already pass after Tasks 1-3.

- [ ] **Step 3: Save before the nested workspace transition**

Restore the original node on Cancel. Pass the composed Nested Board metadata payload to the save path before opening its workspace, then resolve the latest node from `documentNodesProvider`.

- [ ] **Step 4: Run focused tests and analyze changed files**

Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Run: `flutter test --no-pub test/features/nested_board/nested_board_editor_test.dart --name 'nested board edits and saves its inline task list'`
Run: `flutter test --no-pub test/features/nested_board/nested_board_editor_test.dart --name 'nested board opens the full Kanban editor'`
Run: `flutter test --no-pub test/features/nested_board/nested_board_editor_test.dart --name 'nested Kanban Add Card stays visible on narrow screens'`
Expected: PASS for the requested inline flows.

Run: `flutter test --no-pub test/features/nested_board/nested_board_editor_test.dart`
Expected: The existing nested JSON import, shared-editor note, and Shapes & Links toolbar-label tests remain at their baseline failures.

Run: `dart analyze lib/features/canvas/presentation/widgets/todo_list_inline_editor.dart lib/features/canvas/presentation/widgets/table_matrix_editor_modal.dart lib/features/canvas/presentation/widgets/column_card_editor_modal.dart test/features/canvas/inline_card_edit_resize_test.dart test/features/nested_board/nested_board_editor_test.dart`
Expected: No issues found.

Run: `dart analyze --format machine lib/features/canvas/presentation/widgets/canvas_editor_surface.dart`
Expected: No errors; retain the 7 existing unused-element warnings and 4 curly-brace infos in that file without changing unrelated code.
