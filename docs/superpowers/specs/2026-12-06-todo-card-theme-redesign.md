# Theme-aware To-do Card Redesign

Status: Proposed

## Intent

Align the To-do card's canvas and inline-edit appearances with the active app theme. Keep the canvas as the work surface and preserve task content, node bounds, and edit behavior.

## Goals

- Recompute the card surface, text, border, accent, and priority colors from the active `AppTokens` / `CanvasRenderTokens` in both read and edit states.
- Make existing To-do cards update visually when the app palette or brightness changes, without rewriting their document payloads.
- Replace stark black edit fields with restrained theme surfaces, hairline borders, compact typography, and clear task/action hierarchy.
- Preserve scrolling, filters, progress, task editing, Save, Cancel, and the existing card dimensions.

## Selected Approach

Use the active app theme for the entire To-do card, including existing cards with previously saved custom colors, as selected by the user. Keep legacy payload color fields serialized for compatibility, but do not use them to render the card while theme-driven rendering is active.

Use the existing canvas token/default pipeline where possible. Map priority and completion states to semantic theme roles. Do not add hard-coded screen colors or dependencies.

## Alternatives Considered

- Preserve each payload's saved colors and theme only the editor controls. This protects custom appearance but does not satisfy dynamic card theming.
- Restyle only the inline editor. This leaves the read state inconsistent with the edit state.
- Selected: theme both states and allow existing cards to follow palette and brightness changes.

## Non-goals

- Change other canvas card types, app-wide theme tokens, persistence format, permissions, or standalone To-do dialogs.
- Change task content, completion state, filtering, or card geometry.

## Acceptance

- Existing To-do cards update their visible colors when the active palette or brightness changes, in both read and inline-edit states.
- Theme changes do not mutate the node payload or task data.
- Text and interactive states retain sufficient contrast; compact cards do not overflow and editor content remains scrollable.
- Existing Save/Cancel and resize behavior remains unchanged.
