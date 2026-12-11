# GymGenie Mobile — Phase 2 Design System & UX Specification

## 1. Visual Direction
- **Tone:** Clean, energetic, and calm. Content-first hierarchy with **one primary action per screen** and zero heavy decorative blur/shadow effects.
- **Material 3** (`useMaterial3: true`) with full **Light**, **Dark**, and **System** (`ThemeMode.system`) support.
- **Device `ThemeMode.system` protection:** Saving `ThemeMode.system` locally in Hive (`app_theme = 'system'`) is never overwritten by remote `user_preferences.theme` (`'light' | 'dark'`) at app start or after auth changes.
- **Brand palette (no fuchsia in primary UI):**
  - **Primary Blue:** `#2563EB` (`primary600`) for primary CTAs, active tabs, and focus rings.
  - **Energy Orange:** `#F97316` (`energy500`) / `#C2410C` (`energy700` light) / `#FB923C` (`energy400` dark) for athletic highlights and attention indicators.
  - **Slate Neutrals:** `#F8FAFC`–`#020617` (`surface50`–`surface950`).
  - **Legacy fuchsia (`#D946EF`):** Removed from all primary UI tokens, themes, and gradients.
- **Bundled offline fonts (matching GymGenie Web):**
  - `Inter` (Regular 400, Medium 500, SemiBold 600, Bold 700) in `assets/fonts/Inter-*.ttf`.
  - `NotoSansArabic` (Regular 400, Medium 500, SemiBold 600, Bold 700) in `assets/fonts/NotoSansArabic-*.ttf`.
  - Locale-aware selection: English uses `Inter` with `NotoSansArabic` fallback; Arabic uses `NotoSansArabic` with `Inter` fallback.

---

## 2. Design Token Reference (`lib/core/theme/app_theme.dart`)

### Color & Semantic Contrast Tokens (WCAG AA >= 4.5:1)
| Token | Light Mode | Dark Mode | Usage |
| --- | --- | --- | --- |
| `primary` / `onPrimary` | `#2563EB` / `#FFFFFF` | `#2563EB` / `#FFFFFF` | Primary buttons, focus borders |
| `secondary` / `onSecondary` | `#C2410C` / `#FFFFFF` | `#FB923C` / `#020617` | Secondary/energy accents |
| `energy` / `energyContainer` | `#F97316` / `#FFF7ED` | `#F97316` / `#431407` | Attention chips & athletic badges |
| `background` | `#F8FAFC` | `#020617` | Scaffold canvas |
| `surface` / `surfaceVariant` | `#FFFFFF` / `#F1F5F9` | `#0F172A` / `#1E293B` | Cards, inputs, navigation bar |
| `onSurface` / `onSurfaceMuted` | `#0F172A` / `#475569` | `#F1F5F9` / `#94A3B8` | Primary & secondary text |
| `outline` / `outlineStrong` | `#E2E8F0` / `#CBD5E1` | `#334155` / `#475569` | 1dp card & input borders |
| `successContainer` / `onSuccessContainer` | `#F0FDF4` / `#166534` | `#052E16` / `#BBF7D0` | Active status chips |
| `warningContainer` / `onWarningContainer` | `#FFFBEB` / `#92400E` | `#451A03` / `#FDE68A` | Expiring/offline banners |
| `errorContainer` / `onErrorContainer` | `#FEF2F2` / `#991B1B` | `#450A0A` / `#FECACA` | Expired/error states |

### Spacing (4/8 Grid), Radius, Tap Targets & Motion
- **Spacing:** `spacingXs = 4`, `spacingSm = 8`, `spacingSmMd = 12`, `spacingMd = 16`, `spacingLg = 24`, `spacingXl = 32`, `spacing2xl = 40`, `spacing3xl = 48`.
- **Radius:** `radiusXs = 4`, `radiusSm = 8`, `radiusMd = 12`, `radiusLg = 16`, `radiusXl = 24`, `radiusFull = 999`.
- **Minimum touch target:** `tapTarget = 48dp` on all buttons, icon buttons, inputs, and list rows.
- **Motion:** `animationFast = 140ms`, `animationMedium = 220ms`, `animationSlow = 320ms`.

---

## 3. Shared Component Library (`lib/core/design_system/`)
| Component | File | Purpose |
| --- | --- | --- |
| `GgScaffold` | `gg_scaffold.dart` | Responsive page scaffold (`840dp` tablet max width, directional padding, optional refresh & bottom action bar) |
| `GgButton` | `gg_button.dart` | 5 variants (`primary`, `secondary`, `outlined`, `ghost`, `danger`), `>= 48dp` height, loading double-submit guard |
| `GgTextField`, `GgPasswordField` | `gg_inputs.dart` | Token inputs with `forceLtr` for emails/phones in RTL and localized visibility toggle semantics |
| `GgCard` | `gg_card.dart` | `standard`, `muted`, and `highlighted` 1dp bordered surfaces |
| `GgStatTile` | `gg_stat_tile.dart` | Responsive KPI metric tile for 2-column phone / 4-column tablet grids |
| `GgListRow` | `gg_list_row.dart` | `56dp+` min-height row with RTL-aware chevron and optional divider |
| `GgStatusChip` | `gg_status_chip.dart` | 6 semantic tones (`neutral`, `info`, `success`, `warning`, `danger`, `energy`) |
| `GgAvatar` | `gg_avatar.dart` | Token-styled avatar wrapping `UserAvatar` with initials and optional online dot |
| `GgBottomSheet` | `gg_bottom_sheet.dart` | Keyboard-safe modal bottom sheet with drag handle and semantic close control |
| `GgConfirmDialog` | `gg_confirm_dialog.dart` | Primary and destructive confirmation dialog |
| `GgSkeletonBox`, `GgSkeletonCard`, `GgSkeletonList` | `gg_skeleton.dart` | Calm, non-blocking loading placeholders |
| `GgEmptyState`, `GgErrorState`, `GgOfflineState` | `gg_feedback_states.dart` | Honest empty, recoverable error, and offline network states |
| `ComponentGalleryPage` | `gallery/component_gallery_page.dart` | Debug-only live catalog reachable at `/debug/gallery` when `kDebugMode` is true |

---

## 4. Screen Map & `go_router` Navigation Architecture

```mermaid
flowchart TD
  Splash["/ (Splash)"] --> AuthCheck{"Authenticated?"}
  AuthCheck -- "No" --> Login["/login"]
  Login --> Forgot["/forgot-password"]
  Login --> Reset["/reset-password"]
  AuthCheck -- "Yes & mustChangePassword" --> MandatoryReset["/reset-password?mandatory=true"]
  AuthCheck -- "Yes & Active Profile" --> RoleGate{"Profile Role"}
  AuthCheck -- "Yes & Deactivated/Error" --> Blocked["/home (AccessBlockedScaffold)"]

  RoleGate -- "owner" --> OwnerShell["Owner Shell (4 Stateful Tabs)"]
  OwnerShell --> O1["/owner/overview (Overview)"]
  OwnerShell --> O2["/owner/people (People: Trainees/Trainers)"]
  OwnerShell --> O3["/owner/subscriptions (Subscriptions)"]
  OwnerShell --> O4["/owner/chat (Chat)"]

  RoleGate -- "trainer" --> TrainerShell["Trainer Shell (4 Stateful Tabs)"]
  TrainerShell --> T1["/trainer/today (Today)"]
  TrainerShell --> T2["/trainer/trainees (Trainees)"]
  TrainerShell --> T3["/trainer/plans (Plans)"]
  TrainerShell --> T4["/trainer/chat (Chat)"]

  RoleGate -- "trainee" --> TraineeShell["Trainee Shell (5 Stateful Tabs)"]
  TraineeShell --> M1["/trainee/home (Home)"]
  TraineeShell --> M2["/trainee/workout (Workout)"]
  TraineeShell --> M3["/trainee/nutrition (Nutrition)"]
  TraineeShell --> M4["/trainee/progress (Progress)"]
  TraineeShell --> M5["/trainee/chat (Chat)"]

  OwnerShell --> Settings["/settings (AppBar)"]
  TrainerShell --> Settings
  TraineeShell --> Settings
  Settings -. "kDebugMode only" .-> Gallery["/debug/gallery (Component Gallery)"]
```

### Guard Rules (`lib/core/router/go_router_provider.dart`)
1. **Debug Guard:** `/debug/*` redirects away whenever `enableDebugRoutes` (`kDebugMode`) is `false`.
2. **Auth Guard:** Unauthenticated access to any protected route—and mid-session sign-out or session expiry—immediately redirects to `/login`.
3. **Mandatory Password Guard:** `mustChangePassword == true` locks navigation strictly onto `/reset-password?mandatory=true` until cleared.
4. **Role Guard:** Cross-role routes (`/owner/*`, `/trainer/*`, `/trainee/*`) immediately redirect to the authenticated user's own role home route.
5. **State Preservation:** Each role uses `StatefulShellRoute.indexedStack`, keeping scroll positions, search queries, and filters alive across tab switches.

---

## 5. Main User Flows

```mermaid
flowchart LR
  subgraph OwnerFlow["Owner Flow"]
    OStart["Overview Tab"] --> OAttn["See Expiring/Expired Badge"]
    OAttn --> OSub["Tap Review Subscriptions"]
    OSub --> OSelect["Select Trainee"]
    OSelect --> ODetail["Trainee Details & Subscription Action"]
  end

  subgraph TrainerFlow["Trainer Flow"]
    TStart["Today Tab"] --> TList["Assigned Trainees List"]
    TStart --> TCTA["Tap Build or Update Plan"]
    TList --> TWork["Trainee Plan Workspace"]
    TCTA --> TPlans["Plans Tab"]
  end

  subgraph TraineeFlow["Trainee Flow"]
    MStart["Home Tab"] --> MToday["See Today's Workout & Macro Targets"]
    MToday --> MExec["Start Workout / View Full Workout or Nutrition Tabs"]
  end
```

---

## 6. Role Sample Screens & Visual Golden Coverage
All 4 visual targets are verified in `test/design_system/phase2_goldens_test.dart` with real `Inter`, `NotoSansArabic`, and `MaterialIcons` fonts loaded across **Light/Dark × English (LTR)/Arabic (RTL)** (16 golden PNGs in `test/design_system/goldens/`), plus `320dp` width & `1.3x` text scale overflow tests:
1. **Component Gallery:** `gallery_{light,dark}_{en,ar}.png`
2. **Owner Sample (`Overview`):** `owner_sample_{light,dark}_{en,ar}.png`
3. **Trainer Sample (`Today`):** `trainer_sample_{light,dark}_{en,ar}.png`
4. **Trainee Sample (`Home`):** `trainee_sample_{light,dark}_{en,ar}.png`
