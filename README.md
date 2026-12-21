# RepBite (Flutter client)

Personal, **100% offline-first** workout + nutrition tracker.
Local source of truth is Drift/SQLite on-device; a private Golang VPS
REST API is only a sync/backup/AI-analysis peer — the app is fully
usable with no network.

> Tahap 1–3 tersedia: database offline-first, autentikasi dan sinkronisasi,
> shell Beranda/Latihan/Nutrisi, pencatatan workout dan nutrisi, grafik
> progres, serta antrean analisis foto makanan. Kontrak backend:
> `docs/backend-api-contract.md`.

## Run it (first time)

```powershell
flutter pub get
# Generate Drift code (app_database.g.dart, *.g.dart for DAOs).
# Required after every schema change — generated files are then committed.
dart run build_runner build --delete-conflicting-outputs

flutter analyze
flutter test

Copy-Item .env.example .env
# Edit .env with the backend URL and Google Web client ID.
flutter run --dart-define-from-file=.env

# Release APK — must pass the same env file, or it ships with empty
# defaults (emulator-only BASE_URL, no Google client ID → login fails):
flutter build apk --release --dart-define-from-file=.env
```

`BASE_URL` defaults to `http://10.0.2.2:8080` (Android emulator → host).
For a physical phone, use the computer's LAN IP instead of `10.0.2.2`.
`.env` is ignored by Git; the checked-in `.env.example` is only a
template. Never hardcode the VPS URL in widgets/repositories — read
`lib/core/config/env.dart`.

## Architecture (feature-first + clean layers)

```
lib/
  main.dart                  entry: ProviderScope + RepBiteApp
  app/                       root widget + SessionGate (lifecycle 7-day check)
  core/
    config/                  Env (--dart-define-from-file)
    constants/               AppConstants, DB string constants (status/source/meal)
    database/
      tables/                Drift tables (this stage's deliverable)
      daos/                  SplitDao / WorkoutDao / NutritionDao / FoodPresetDao / DailyTargetDao
      migrations/            schema v1: createAll + indexes, FK/WAL pragmas
      seeds/                 dev-only sample split + presets (idempotent)
      connection.dart        NativeDatabase file / in-memory for tests
      app_database.dart      @DriftDatabase root (schemaVersion from AppConstants)
    error/                   typed AppFailure hierarchy
    network/                 DioClient + AuthInterceptor (Bearer + 401 wipe), error mapper, endpoints
    session/                 SessionManager: sliding 7-day window in secure storage
    storage/                 SecureStorage abstraction (plugin impl + test fake)
    sync/                    SyncService (push → photo upload → pull LWW), JSON mappers, connectivity
    providers/               Riverpod wiring: DB/DAOs + session/dio/sync/auth
    utils/                   dates, volume/1RM math, progressive-overload logic, UUIDs
  features/
    auth/                    GoogleAuthService, AuthRepository, LoginScreen, AuthController
    workout/                 offline workout service, templates, active session, rest timer, progress
    nutrition/               logging/photo services, presets, targets, daily dashboard
    home/                    Beranda + persistent bottom navigation shell
  shared/                    theme + reusable widgets
test/                        pure-logic tests + in-memory Drift tests
```

### Stage 3 behavior

- **Navigation:** authenticated users land on Beranda and can switch between
  Beranda, Latihan, and Nutrisi without losing each tab's current state.
- **Workout:** create/edit splits, workout days, and exercises; start or resume
  a session; log sets offline; use the rest timer and progressive-overload
  suggestions; review volume and estimated 1RM progress.
- **Nutrition:** log meals manually or from a one-tap preset; edit daily
  calorie/macro targets; review totals by local calendar day. Presets retain
  serving-based macros and usage ranking.
- **Photo queue:** camera/gallery images are compressed to JPEG (at most
  800×800, quality 75) and stored under app documents before a `pending_photo`
  row is created. Offline photos remain queued until the backend analyzes
  them. iOS camera and photo-library usage descriptions are included.
- **Development seed:** the first authenticated debug launch seeds a sample
  workout split, exercises, nutrition presets, and daily targets. It is
  idempotent, stays local (not queued for VPS sync), and is not run in
  release builds.

## Post-release roadmap

1. **Onboarding and personalization:** collect user preferences and help
   configure training and nutrition targets.
2. **Progress insights:** expand historical charts and provide period-based
   workout and macro summaries.
3. **Reliability and polish:** improve sync diagnostics/retry visibility,
   accessibility, localization, and end-to-end testing on Android and iOS.
4. **Release readiness:** validate production OAuth/backend configuration,
   privacy disclosures, app-store metadata, and backup/recovery procedures.

## Sync contract baked into every table

| Column        | Meaning                                                              |
|---------------|----------------------------------------------------------------------|
| `id`          | Client-generated UUID v4 — created offline, pushed as-is             |
| `created_at`  | Row birth (device clock)                                             |
| `updated_at`  | Last-write-wins clock for push/pull conflicts                        |
| `is_synced`   | `false` = queued for Stage 2 push (single queue predicate)           |
| `is_deleted`  | Soft-delete tombstone — synced rows are never hard-deleted locally   |
| `local_image_path` | (`nutrition_logs` only) compressed photo under app documents    |

Status/source values are plain TEXT + SQL `CHECK` constraints
(`lib/core/constants/db_constants.dart`) so the wire format to the
Golang backend is exactly the stored string and new values don't need
codegen changes.

### Tables

1. `splits` — named template (Upper/Lower, PPL…), one active by hint.
2. `workout_days` — day in a split (`weekday` 1–7 optional, colour hint).
3. `exercises` — planned movement + targets (sets, rep range, weight,
   `+2.5 kg` increment, per-exercise rest seconds).
4. `workout_sessions` — performed session; `workout_day_id` SET NULL on
   template delete so history survives; `total_volume_kg` cached.
5. `set_logs` — performed sets with previous-session snapshots
   (`previous_weight_kg/reps`) and frozen exercise name/order for history.
6. `food_presets` — 1-tap offline favourites (macros per serving,
   usage ranking signals).
7. `nutrition_logs` — meal log; `sync_status ∈ {synced, pending,
   pending_photo, failed}` with `is_synced ⇔ sync_status = synced`.
   Offline photos: `pending_photo` + `local_image_path`, macros are a
   user estimate until the VPS AI result overwrites them.
8. `daily_targets` — deliberate addition: singleton dashboard targets
   (persisted + syncable; secure storage is for tokens only).

### Key invariants

- Mutate sync state **through DAOs** — they stamp `updated_at` and
  `is_synced=false` on every write, and keep `is_synced`/`sync_status`
  consistent for nutrition rows.
- History rows snapshot names/macros at log time; editing a template or
  preset never rewrites the past.
- Session expiry + 401 handling live in Stage 2 (`SessionManager` /
  `DioClient` interceptor) — secure-storage keys are reserved in
  `AppConstants` (`session_token`, `last_active_at`, `user_id`, `last_sync_at`).

## Stage 2 behaviour notes

- **Sliding session:** startup/resume → idle `> 7d` wipes the session and
  shows Google login (even offline); `≤ 7d` rewrites `last_active_at` and
  enters the app offline. Corrupt timestamps are treated as expired.
- **401 anywhere** (sync, photo upload, future calls) wipes the local
  session via the Dio interceptor; `SessionGate` then routes to login.
  The Google exchange endpoint itself uses `skipAuth`, so a rejected
  Google token surfaces as `AuthFailure` without touching a valid session.
- **Sync cycle:** push JSON (accepted ids only) → upload `pending_photo`
  queue → pull with `since` cursor, LWW per row. `mark*Synced` never bumps
  `updated_at`. Single-flight; auto-runs on login, resume, and when
  connectivity returns. Offline/no-token cycles are skipped silently.
- **Photo failures** (missing file, bad body, 5xx) keep the row
  `pending_photo` — the "Menunggu koneksi untuk analisis AI" badge and the
  next-cycle retry both keep working. Only 401 aborts the cycle.

## Tests

`flutter test` covers pure-logic behavior, in-memory Drift persistence,
session expiry, auth/network behavior, sync mappings and cycle behavior,
workout calculations, and nutrition logging/queue behavior. On Windows,
ensure a compatible `sqlite3.dll` is on `PATH` when running tests that use
Drift's native in-memory database.

Run `flutter analyze` and `flutter test` before release. Regenerate Drift
output after schema changes using:

```powershell
dart run build_runner build --delete-conflicting-outputs
```
