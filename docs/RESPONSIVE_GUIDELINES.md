# Jotlook — Responsive & Cross-Platform Guidelines

Implemented via `JotlookLayoutInfo` (`lib/core/design_system/jotlook_tokens.dart`) and `JotlookResponsiveBody` (`lib/core/design_system/jotlook_components.dart`).

## 1. Active Platform Targets

| Platform | Repository Status | Layout Strategy |
|---|---|---|
| **Android Phone & Foldable** | Supported (`android/`) | Single-column ergonomic feeds, floating bottom capsule dock (`maxWidth: 360`), 3-column Library grid |
| **Android Tablet & Large Foldable** | Supported (`android/`) | Left `NavigationRail` (`width >= 720dp`), centered reading column (`640–760dp`), 2-column Onboarding grid, 4–5 column Library grid |
| **iPhone & iPad** | Supported (`ios/`) | Same responsive Flutter layout & `SafeArea` notch/Dynamic Island insets; native Xcode verification noted in Manual Steps |
| **Web / Windows / macOS / Linux** | Not configured in repository | No fake desktop/web scaffolding added; layout rules remain cleanly extensible via `JotlookLayoutInfo` |

## 2. Breakpoint & Density Matrix

| Breakpoint Class | Width Range (dp) | Horizontal Padding | Reading Max Width | Workspace Max Width | Navigation Pattern | Library Grid Columns |
|---|---|---:|---:|---:|---|---:|
| **Compact (Phone)** | `< 600` (`320`–`430`) | `16dp` | Viewport | Viewport | Floating Bottom Dock | `3` |
| **Medium / Tablet** | `600` – `1023` (`600`, `768`, `820`) | `24dp` | `640dp` | `860dp` | Bottom Dock (`< 720dp`) / Left `NavigationRail` (`>= 720dp`) | `4` |
| **Expanded (Wide Tablet / Split)** | `>= 1024` (`1024`, `1280`+) | `32dp` | `760dp` | `1120dp` | Left `NavigationRail` (`88dp`) | `5` |

## 3. Screen-Specific Responsive Safeguards

- **Hub Shell (`CalendarHubScreen`):** Automatically switches from the mobile bottom floating capsule dock to a persistent `88dp` left `NavigationRail` (featuring `JotlookBrandMark`, direct Camera CTA, and Desk / Map / Studio destinations) at `width >= 720dp`.
- **Onboarding (`PersonaSetupScreen`):** Single-column stack on phones; crisp 2-column grid on tablets (`width >= 600dp`), wrapped in `JotlookResponsiveBody(wide: !layout.isCompact)`.
- **Security (`PinLockScreen`):** Keypad constrained to `maxWidth: 320dp` so numeric buttons stay comfortably thumb-reachable instead of spreading across tablet viewports.
- **Modal Bottom Sheets (`showJotlookFrostedSheet`):** Automatically constrained to `maxWidth: 560dp` on non-compact viewports and padded with `MediaQuery.viewInsets.bottom` for keyboard avoidance.
- **Camera Viewfinder (`CameraHomeScreen`):** Edge-to-edge `SafeArea` + `CameraStageGeometry` keeps organic preview, floating bubbles, shutter wheel, and utility controls balanced across compact (`360dp`) through tall (`430dp+`) phones without overlapping system bars.
- **Safe Areas & System Bars:** `SystemUiMode.edgeToEdge` paired with `AnnotatedRegion<SystemUiOverlayStyle>` (`jotlookSystemOverlayStyle(isDark)`) guarantees readable status bar and navigation bar icons in both Dark and Light modes.
