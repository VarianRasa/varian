# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

General creative practitioners who move between many kinds of tools. The main working context is a collaborative, desktop-first canvas editor.

## Product Purpose

Varian helps people create, organize, and inspect creative canvas content. Success means the canvas remains the primary work area while the right tools and context are easy to find.

## Operating Context

Users work in projects and workspaces, switch between creative tools, and organize canvas content with layers and inspectors. The design system describes the product as desktop-first and collaborative.

## Capabilities and Constraints

- The existing Flutter application includes canvas editing, workspaces, layers, inspectors, creative tool panels, collaboration, import/export, and connected services.
- Preserve existing functionality, business logic, state management, routing, canvas engine, and integrations during UI work.
- Keep detailed feature inventory in the codebase; do not infer unsupported product claims from implementation names.

## Brand Commitments

- Preserve the Varian name, existing logo, and established visual identity.
- `design-system/varian/MASTER.md`, `design-system/varian/tokens.json`, and `lib/app/theme.dart` own the UI system. This record does not define a second visual authority.

## Evidence on Hand

- App entry point and features: `lib/`.
- Brand mark: `assets/image/Logo.png`.
- Established UI specification: `design-system/varian/MASTER.md` and `design-system/varian/tokens.json`.

## Product Principles

- Keep the canvas prominent and use its space for the work.
- Make many tools feel predictable through shared patterns and contextual controls.
- Keep information compact while preserving clear labels, states, and accessible interaction.
- Preserve user work and existing product behavior while improving the interface.

## Accessibility & Inclusion

Follow the Varian design system's requirements for accessible names and states, keyboard navigation, visible focus, reduced motion, text scaling, contrast, and non-color state cues. Audit touch targets on mobile and keyboard/mouse targets on desktop.
