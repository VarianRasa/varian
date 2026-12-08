# Canvas Inline Card Edit and Resize

Status: Proposed

## Intent

Keep To-do List, Table Matrix, Column Card, and Nested Board editing attached to
their canvas cards. Selection changes and resize gestures must not discard a
draft or close the editor.

## Goals

- Keep each card's current canvas dimensions when edit mode starts.
- Make editor content scroll within the card when it does not fit.
- Keep the editor and draft active while resizing the selected card.
- Save commits the draft and final card bounds, then exits edit mode.
- Cancel discards the draft, restores the starting bounds, and exits.
- Give embedded Column Card editing explicit Save and Cancel actions.

## Non-goals

- Change standalone editor dialogs or their current sizing.
- Change card rendering outside edit mode.
- Change permissions, collaboration, or nested-board workspace behavior.

## Approaches

1. Keep the in-canvas editor at the current card size and scroll its content.
   Selected because it matches the requested fixed-size behavior and keeps
   editing in context.
2. Temporarily enlarge cards to fit each editor. Not selected because the user
   chose to preserve current dimensions.
3. Move editing to a docked panel. Not selected because resizing and editing
   would no longer happen on the card.

## Behavior

- Do not finish inline editing merely because a select-tool gesture starts.
- Keep resize handles reachable above or outside the editor surface; let resize
  updates rebuild the editor bounds without recreating its draft state.
- Keep edits local until Save. Commit the payload and current bounds together.
- Cancel restores the original node, including bounds, and discards the draft.
- Nested Board's Open Workspace action saves the metadata draft before opening
  the nested workspace.

## Acceptance

- For all four card types, changing a field and resizing leaves the editor open
  and preserves the draft.
- Save keeps the changed content and bounds, then closes the editor.
- Cancel restores the original content and bounds.
- Small default card sizes lay out without overflow; editor content is reachable
  through scrolling.
