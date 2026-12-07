# 🧞 GymGenie

## Standalone Mobile project

This directory is the independent Flutter application. It does not depend on the Web application. Use Flutter SDK **3.35 or newer** (the lockfile also requires Dart **3.9 or newer**) and run commands from this directory.

1. Copy `.env.example` to `.env` and configure `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and the optional AI/feature-flag settings. Use only client-safe keys; never put a Supabase service-role key in the bundled Flutter environment.
2. Install dependencies with `flutter pub get`.
3. Run locally with `flutter run`.
4. Check the project with `flutter analyze` and `flutter test`.
5. Build with `flutter build apk` or `flutter build ios` on macOS with Xcode installed.

The app has its own Supabase client and session storage. Supabase migrations and backend source are kept in the separate `GymGenie-Supabase` directory.

<div align="center">
  <h3>A Premium Workout Library & AI-Powered Fitness Tracker</h3>
  <p>Built with Flutter, Riverpod, Supabase, and a custom FastAPI AI Microservice.</p>
</div>

---

## 🚀 1. Project Overview

**GymGenie** is a standalone Flutter client for gym owners, trainers, and trainees, backed by the shared Supabase project. The mobile product is being rebuilt around role-specific gym management and fitness workflows.

**Target Users:** Fitness enthusiasts, gym-goers, and athletes who want a frictionless way to discover workouts, generate personalized routines, and track nutrition through simple natural language.

**Key Value Proposition:**
The mobile app must use the existing authenticated backend and its row-level security. Account registration is owner-managed; public sign-up and guest sessions are not available in the mobile client.

## Mobile rebuild status

- Authentication now resolves role and activation from the authenticated user's `profiles` row.
- Owner, Trainer, and Trainee have separate mobile navigation structures.
- The Owner can view trainer and trainee lists, provision trainer accounts through `create-staff-account`, and request account activation changes through `toggle-account-status`.
- Trainers see only trainees returned through their active `trainer_assignments` rows.
- Light/dark theme and English/Arabic locale selections apply immediately and persist locally, with best-effort sync to the signed-in user's `user_preferences` row. Arabic RTL direction is enabled; complete translation of legacy screens remains incomplete.
- Workout plans, nutrition tracking, subscriptions, messaging, notifications, and full profile/settings workflows are still being implemented. Sections without a connected workflow are identified in the app rather than populated with sample business data.
- The current audit and backend compatibility findings are in [`docs/mobile-product-audit.md`](docs/mobile-product-audit.md).

---

## 🏗️ 2. Architecture

The application strictly follows a **Feature-First Clean Architecture** principles, combining Domain-Driven Design (DDD) with modern Flutter patterns.

- **Separation of Concerns:** The codebase is split into independent features. Each feature is isolated, containing its own Domain (entities, use cases), Data (repositories, services), and Presentation (UI, Riverpod notifiers) layers.
- **State Management:** Fully reactive using **Riverpod** (`flutter_riverpod` & `riverpod_annotation`). State is managed through `AsyncNotifier` and `Provider`, ensuring minimal rebuilds and declarative data flow.
- **Dependency Injection:** Riverpod providers act as the DI container, scoping dependencies cleanly across the app lifecycle.

---

## 🧩 3. Features

* **🔐 Secure Authentication:** Supabase sign-in, password recovery, and role checks against the database profile.
* **📚 Rich Workout Library:** Browse categorized exercises by muscle group, complete with detail pages and integrated YouTube video players.
* **🧠 Smart Workout Generator:** Generate personalized, multi-day workout routines based on fitness goals (Muscle Gain, Fat Loss, Strength) and experience levels.
* **🍏 NLP Nutrition Tracker:** Simply type *"I ate 200g chicken and 1 cup of rice"*, and the AI backend instantly extracts the items, matches them to a local nutrition database, and calculates complete macros.
* **🛡️ Offline Resilience:** If the AI backend goes down, the app automatically fails over to a local Regex Fallback Parser to keep the user experience uninterrupted.
* **💎 Luxury UI:** Immersive dark theme featuring `GlassCard` (BackdropFilter) components, neon accents, and smooth custom page transitions.

---

## 🛠️ 4. Tech Stack

* **Frontend:** Flutter SDK (`^3.5.3`)
* **State Management:** Riverpod (`flutter_riverpod`, `riverpod_annotation`)
* **Backend (DB/Auth):** Supabase (`supabase_flutter`)
* **Backend (AI Microservice):** FastAPI + Hugging Face Spaces (Python)
* **Local Storage / Cache:** Hive (`hive_flutter`)
* **Navigation:** Native custom `AppRouter`
* **Styling:** Google Fonts, Custom Glassmorphism

---

## 📁 5. Project Structure

```text
lib/
 ├── core/                  # Core infrastructure and shared utilities
 │    ├── auth/             # Authentication guards
 │    ├── config/           # Environment configuration (EnvConfig)
 │    ├── network/          # API Response models & Connectivity checks
 │    ├── router/           # AppRouter and named routes
 │    ├── services/         # Global services (Hive, Supabase providers)
 │    ├── theme/            # AppTheme, colors, typography
 │    └── widgets/          # Global reusable UI components (Shimmer, ErrorRetry)
 │
 ├── features/              # Feature-first modules
 │    ├── ai_module/        # AI Trainer (Workouts & Nutrition tracking)
 │    │    ├── data/        # API services and data engines
 │    │    ├── domain/      # Entities and UseCases
 │    │    └── presentation/# UI Pages and Riverpod Notifiers
 │    ├── auth/             # Login / Registration screens
 │    ├── exercises/        # Workout library and video player
 │    ├── home/             # Main dashboard
 │    └── splash/           # Initialization screen
 │
 └── main.dart              # Entry point, DI setup, environment initialization
```

---

## ⚙️ 6. Setup & Installation

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (`>= 3.5.3`)
- A [Supabase](https://supabase.com/) project
- A Hugging Face account (to deploy the AI backend)

### Step-by-Step

1. **Clone the repository:**
   ```bash
   git clone https://github.com/yourusername/gymgenie.git
   cd gymgenie
   ```

2. **Install dependencies:**
   ```bash
   flutter pub get
   ```

3. **Configure Environment:**
   Copy the example config and fill in your keys:
   ```bash
   cp .env.example .env
   ```

4. **Run Code Generation (for Riverpod/Freezed):**
   ```bash
   flutter pub run build_runner build --delete-conflicting-outputs
   ```

5. **Run the App:**
   ```bash
   flutter run
   ```

---

## 🔐 7. Environment & Config

Environment variables are loaded securely at runtime using `flutter_dotenv` and exposed through a type-safe `EnvConfig` class.

**Required Keys (`.env`):**
- `SUPABASE_URL` / `SUPABASE_ANON_KEY`: For authentication and database.
- `HUGGING_FACE_FOOD_PARSER_URL`: Your deployed AI microservice endpoint.
- `API_KEY`: Custom security header (`x-api-key`) to authorize with your FastAPI backend.

> ⚠️ **Security Note:** The `.env` file is strictly ignored in `.gitignore` to prevent secret leakage.

---

## 📡 8. API Integration

### AI Microservice Communication
The frontend communicates with a Python/FastAPI microservice via the `FoodParserService`. 
- **Endpoint:** POST `/v1/parse`
- **Payload:** `{"text": "user input"}`
- **Security:** Sends `x-api-key` header to pass the backend's timing-safe HMAC validation.

### Resilience Strategy
- **Smart Retries:** The client implements exponential backoff for `429 Too Many Requests` or `5xx` errors.
- **Graceful Degradation:** If the backend exceeds the unified timeout threshold (8s), the app falls back to a built-in `LocalFallbackParser`.
- **UI Feedback:** When fallback mode engages, the UI surfaces a subtle `⚠️ AI unavailable — using local estimation` banner without interrupting the user flow.

---

## ⚡ 9. Performance Considerations

1. **O(1) State Access:** Riverpod enables ultra-fast provider reads without traversing the widget tree.
2. **Local Caching:** `Hive` is initialized at startup to cache frequently accessed data, reducing unnecessary network calls.
3. **Optimized Glass UI:** `BackdropFilter` is used judiciously within `ClipRRect` bounds to ensure smooth 60fps rendering without full-screen blur overhead.
4. **Lazy Loading:** `ListView.builder` is utilized across the app to lazily render exercise catalogs and meal logs.

---

## 🧪 10. Testing

The application architecture is highly testable due to the inversion of control provided by Riverpod.
- **Domain Logic:** Pure Dart classes (`DietEngine`, `LocalFallbackParser`) can be unit tested without Flutter dependencies.
- **Mocks:** The `mocktail` package is included in dev dependencies for stubbing network requests.
- Run tests via: `flutter test`

*(Note: The AI Backend contains comprehensive Python `unittest` contract tests verifying the API schema and circuit breaker logic).*

---

## 🚨 11. Error Handling

- **AsyncValue.guard:** All asynchronous business logic is wrapped in `AsyncValue.guard()` inside Riverpod notifiers, ensuring exceptions are caught and state transitions to `AsyncError`.
- **Global Error UI:** Reusable `_ErrorPanel` and `ErrorRetryWidget` components standardizes how errors are displayed to the user, always providing a "Retry" CTA.
- **AppLogger:** Centralized logging utility (`lib/core/utils/app_logger.dart`) formats and outputs critical errors and initialization events.

---

## 📸 13. UI Description

The application features a modern "Dark Luxury" aesthetic:
- **Background:** Deep obsidian (`#121212`)
- **Accents:** Neon Lime (`#CCFF00`) for high-contrast, energetic calls-to-action.
- **Components:** `GlassCard` widgets mimic frosted glass (`sigmaX: 6, sigmaY: 6`), floating above the background. Buttons utilize animated opacity and neon drop-shadows to provide immediate tactile feedback.

---

## 🤝 14. Contribution Guide

1. Follow the **Feature-First** structure. Do not place feature-specific logic in `core/`.
2. Ensure UI widgets remain "dumb". Move all business logic into `AsyncNotifier` classes.
3. Run `flutter analyze` and `flutter test` before submitting a PR.
4. Update `.env.example` if you add new environment variables.

---

## 🔥 Suggested Improvements (Bonus)

To take GymGenie to the next level, consider the following architecture and feature upgrades:

1. **Migrate to GoRouter:** Replace the native `AppRouter` with `go_router` to support deep-linking, web routing, and easier nested navigation (e.g., persistent bottom nav bars).
2. **Offline-First Sync:** While `Hive` is present, implementing a robust offline-first synchronization engine (using Supabase offline capabilities or a dedicated local DB wrapper) would improve the workout catalog experience in low-connectivity gyms.
3. **Widget & Integration Testing:** Implement comprehensive UI tests (Widget Tests) and end-to-end integration tests using `integration_test` to validate the critical user paths (e.g., Login -> Generate Workout -> Track Meal).
4. **Dependency Injection Strictness:** While Riverpod is excellent for DI, consider extracting pure service locators (like API clients) into `get_it` to further decouple the Domain layer from Flutter-specific packages.
5. **Localization (l10n):** Abstract hardcoded strings in the UI into an `arb` file to support multiple languages out of the box.
