# Theme-aware To-do Card Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make existing To-do cards follow the active app theme in both canvas and inline-edit states.

**Architecture:** `CanvasPainter` already passes `CanvasRenderTokens` to `NodePainter`; the To-do painter will use those semantic roles instead of persisted color fields. `TodoListInlineEditor` will resolve the same theme roles from `context.appTokens`. Keep stored payload colors unchanged.

**Tech Stack:** Flutter, Dart, `flutter_test`.

**Spec:** `docs/superpowers/specs/2026-12-06-todo-card-theme-redesign.md`

## Global Constraints

- Recompute the card surface, text, border, accent, and priority colors from the active `AppTokens` / `CanvasRenderTokens` in both read and edit states.
- Make existing To-do cards update visually when the app palette or brightness changes, without rewriting their document payloads.
- Replace stark black edit fields with restrained theme surfaces, hairline borders, compact typography, and clear task/action hierarchy.
- Preserve scrolling, filters, progress, task editing, Save, Cancel, and the existing card dimensions.
- Change no other canvas card types, app-wide theme tokens, persistence format, permissions, or standalone To-do dialogs.
- Add no dependencies.

## Review Focus

- Existing cards with custom serialized colors must follow the current theme while retaining those values in `TodoListPayload`.
- Light/dark and Blue/Slate themes must keep text, focus, borders, and statuses legible.
- The compact `200×160` card must retain reachable Save/Cancel actions and scrollable content.
- Empty lists, completed items, and priority badges must use consistent semantic states.
- Save and Cancel must preserve existing payload and bounds behavior.

---

### Task 1: Theme-drive the canvas-rendered card

**Files:**
- Modify: `lib/features/canvas/presentation/painters/grid_painter.dart`
- Modify: `lib/features/canvas/presentation/painters/node_painter.dart`
- Create: `test/features/canvas/todo_list_theme_rendering_test.dart`

**Interfaces:**
- Consumes: Existing `NodePainter.paint(..., renderTokens: CanvasRenderTokens)` call path.
- Produces: `CanvasRenderTokens.canvasCardBackground` is derived from `CanvasObjectDefaults.forTokens(tokens).cardBackground`; `_paintTodoList(Canvas canvas, CanvasNode node, CanvasRenderTokens renderTokens)` paints with that canvas-object surface plus theme text, border, accent, and status roles. It does not mutate `TodoListPayload`.

- [x] **Step 1: Write failing renderer tests**

Add `todo list renderer follows active tokens instead of stored colors`: give a To-do node deliberately different persisted colors, render it with `CanvasRenderTokens.fromAppTokens(AppTokens.light)` and `CanvasRenderTokens.fromAppTokens(AppTokens.dark)`, and assert the empty card surface pixels match each set's `canvasCardBackground`. Add `todo list priority badges use semantic theme tokens` to assert a priority badge follows its status token rather than persisted card colors.

- [x] **Step 2: Run the focused tests and confirm failure**

Run: `flutter test --no-pub test/features/canvas/todo_list_theme_rendering_test.dart`
Expected: FAIL because `_paintTodoList` currently reads `backgroundColor`, `accentColor`, and fixed status colors from the payload/code.

- [x] **Step 3: Apply render tokens to To-do painting**

Pass `renderTokens` from the `NodeType.todoList` switch into `_paintTodoList`. Use `canvasCardBackground`, `panelBorder`, `text`, `textMuted`, `accent`, `danger`, `warning`, and `info` for the corresponding visual roles. Keep node geometry and payload values unchanged.

- [x] **Step 4: Verify canvas rendering**

Run: `flutter test --no-pub test/features/canvas/todo_list_theme_rendering_test.dart`
Expected: PASS for light/dark canvas-object surfaces and theme-driven status colors; serialized payload colors remain unchanged.

### Task 2: Theme-drive the inline editor

**Files:**
- Modify: `lib/features/canvas/presentation/widgets/todo_list_inline_editor.dart`
- Modify: `test/features/todo/todo_list_inline_editor_test.dart`

**Interfaces:**
- Consumes: Existing `TodoListInlineEditor.payload`, `onSave`, `onCancel`, and `context.appTokens`.
- Produces: The inline editor resolves its card surface with `CanvasObjectDefaults.forTokens(context.appTokens).cardBackground` and its field, row, text, focus, and action colors from the current `AppTokens`. Save continues to preserve the payload's legacy color fields.

- [x] **Step 1: Write failing theme and payload-preservation tests**

Add `inline editor follows app tokens and preserves legacy color fields on Save`: pump the editor with `AppColorTheme.slate` in light mode and `AppColorTheme.blue` in dark mode; verify its surface matches the canvas object defaults and its text and checkbox colors follow `AppTokens`. Enter a draft and Save; assert the payload's stored background/accent colors remain unchanged. Keep the existing compact-card and Save/Cancel tests.

- [x] **Step 2: Run the focused tests and confirm failure**

Run: `flutter test --no-pub test/features/todo/todo_list_inline_editor_test.dart`
Expected: FAIL because the editor currently derives its main colors from the stored payload.

- [x] **Step 3: Apply semantic theme roles**

Use `context.appTokens` for the editor surface, input and task-row surfaces, borders, text, progress, checkbox, and destructive actions. Preserve current control behavior, spacing, scrolling, and card bounds.

- [x] **Step 4: Verify editor behavior**

Run: `flutter test --no-pub test/features/todo/todo_list_inline_editor_test.dart`
Run: `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`
Expected: PASS with theme changes, payload preservation, and existing resize/Save/Cancel behavior.

### Final verification

- [x] Run `dart format --output=none --set-exit-if-changed lib/features/canvas/presentation/painters/grid_painter.dart lib/features/canvas/presentation/painters/node_painter.dart lib/features/canvas/presentation/widgets/todo_list_inline_editor.dart test/features/canvas/todo_list_theme_rendering_test.dart test/features/todo/todo_list_inline_editor_test.dart`.
- [x] Run `dart analyze lib/features/canvas/presentation/painters/grid_painter.dart lib/features/canvas/presentation/painters/node_painter.dart lib/features/canvas/presentation/widgets/todo_list_inline_editor.dart test/features/canvas/todo_list_theme_rendering_test.dart test/features/todo/todo_list_inline_editor_test.dart`; review any existing diagnostics without changing unrelated code.
- [x] Run `flutter test --no-pub test/features/canvas/todo_list_theme_rendering_test.dart`.
- [x] Run `flutter test --no-pub test/features/todo/todo_list_inline_editor_test.dart`.
- [x] Run `flutter test --no-pub test/features/canvas/inline_card_edit_resize_test.dart`.
- [x] Open the local Flutter app in an isolated browser profile and inspect the card in read/edit states at 1440×900 and 390×844 in the available dark Blueprint theme; verify light/dark mapping with widget tests.
- [x] Confirm the isolated Playwright page showed 0 console errors and no layout overflow; widget tests confirmed payload colors remain unchanged after theme changes.
