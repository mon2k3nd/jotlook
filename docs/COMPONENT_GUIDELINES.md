# Jotlook — Component Guidelines

All shared UI components reside in `lib/core/design_system/jotlook_components.dart`, `lib/core/widgets/jotlook_widgets.dart`, `lib/core/widgets/tactile_artifacts.dart`, and `lib/core/widgets/jotlook_transitions.dart`.

## 1. Brand & Identity

### `JotlookBrandMark`
- Renders official unmodified brand artwork from `assets/branding/`.
- Default `showBadgeFrame: true` wraps the opaque obsidian icon in a proportional rounded square (`24%` corner radius) so white ribbon strokes stay crisp on both Light and Dark surfaces.
- Used on Onboarding (`PersonaSetupScreen`), Lock Screen (`PinLockScreen`), Pro screen (`PaywallScreen`), Tablet `NavigationRail`, and Settings footer. Never used as a generic action icon.

## 2. Actions

### `JotlookButton`
- **Variants:** `primary` (`brandAccentAccessible` `#D61F17` + `#FFFFFF`), `secondary` (`surfaceElevated` + `hairline`), `outline`, `ghost`, `destructive` (`tokens.error` + `#FFFFFF`).
- **Sizes:** `sm` (40dp visual, 48dp hit area), `md` (48dp), `lg` (52dp).
- **States:** Default, Pressed (`0.97` tactile scale, disabled under Reduce Motion), Disabled (`0.45` opacity), Loading (inline spinner).
- **Accessibility:** Enforces `minHeight: 48`, `minWidth: 48`, `Semantics(button: true, enabled: ..., label: ...)`.

### `StrokeIconButton`
- Direct-on-canvas Lucide icon button enforcing `>= 44×44dp` touch bounds, optional `tooltip` (also bound to `Semantics(label: tooltip)`), and Reduce Motion support.

## 3. Forms & Inputs

### `JotlookTextField`
- Filled with `tokens.surfaceSecondary`, `1px` `tokens.hairline` resting border, `1.25px` `tokens.brandAccent` focus border, `tokens.error` validation border, optional prefix icon, and accessible `44×44dp` clear button.

### `JotlookSwitch`
- Minimalist pill toggle (`46×26dp` visual inside `48×44dp` touch target) with `tokens.brandAccent` active track, white thumb, `Semantics(toggled: value)`, and Reduce Motion transition.

### `JotlookSlidingSegment<T>`
- Single-track segmented control (`tokens.surfaceSecondary` track, `tokens.surfaceElevated` / `tokens.surface` thumb, `1px` `tokens.hairline`).

## 4. Surfaces, Data Display & Feedback

### `JotlookSurfaceCard`
- Single-layer architectural container (`tokens.surface` or `tokens.surfaceElevated`, `JotlookRadius.lg`, `tokens.hairline` or `tokens.brandAccent` border when `highlighted: true`). Never nest cards inside cards.

### `JotlookBadge`
- Semantic pill pairing optional 12dp Lucide icon + crisp tabular label across `neutral`, `brand`, `success`, `warning`, `error`, and `info` tones — never communicates status via color alone.

### `JotlookEmptyState`
- Centered architectural empty/permission/error pattern (`maxWidth: 360`): `56×56` Lucide icon container, title, secondary explanation, and optional `JotlookButton`.

### `showJotlookFrostedSheet` & `showJotlookConfirmSheet`
- Clean elevated modal bottom sheet (`tokens.surface`, `JotlookRadius.xl` top corners, `maxWidth: 560` on tablets) paired with standardized `JotlookButton` actions.

### Media Artifacts (`tactile_artifacts.dart`)
- `PostageStampBadge`: Precision Swiss date stamp (`tokens.surface` + `tokens.brandAccent` accent header).
- `TactileCassettePlayer`: Industrial matte 4.5s ambient audio transport with `#FF2D22` active reel & play control.
- `WaxSealEnvelopeOverlay`: Hold-to-unseal Time Capsule surface with `#FF2D22` circular seal ring & progress arc.
- `ArchivalFilmStripBar`: Single-tap Living Film Reel bar with `#FF2D22` play button.
