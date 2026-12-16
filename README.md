# RepBite (Flutter client)

Personal, **100% offline-first** workout + nutrition tracker.
Local source of truth is Drift/SQLite on-device; a private Golang VPS
REST API is only a sync/backup/AI-analysis peer — the app is fully
usable with no network.

> Tahap 1 (this commit): project structure, dependencies, Drift schema,
> DAOs, core constants/utils, and unit tests.
> Tahap 2: `SessionManager`, `DioClient`, `SyncService`, `GoogleAuthService`.
> Tahap 3: `ActiveWorkoutScreen` (+ rest timer, overload badge) and
> `NutritionDashboardScreen`.

## Run it (first time)

```powershell
flutter pub get
# Generate Drift code (app_database.g.dart, *.g.dart for DAOs).
# Required after every schema change — generated files are then committed.
dart run build_runner build --delete-conflicting-outputs

flutter test   # pure-logic + in-memory Drift tests

flutter run `
  --dart-define=BASE_URL=https://<vps-host> `
  --dart-define=GOOGLE_WEB_CLIENT_ID=<web-client-id>.apps.googleusercontent.com
```

`BASE_URL` defaults to `http://10.0.2.2:8080` (Android emulator → host).
Never hardcode the VPS URL in widgets/repositories — read `lib/core/config/env.dart`.

## Architecture (feature-first + clean layers)

```
lib/
  main.dart                  entry: ProviderScope + RepBiteApp
  app/                       root widget (router added in Stage 2)
  core/
    config/                  Env (--dart-define)
    constants/               AppConstants, DB string constants (status/source/meal)
    database/
      tables/                Drift tables (this stage's deliverable)
      daos/                  SplitDao / WorkoutDao / NutritionDao / FoodPresetDao / DailyTargetDao
      migrations/            schema v1: createAll + indexes, FK/WAL pragmas
      seeds/                 dev-only sample split + presets (idempotent)
      connection.dart        NativeDatabase file / in-memory for tests
      app_database.dart      @DriftDatabase root (schemaVersion from AppConstants)
    error/                   typed AppFailure hierarchy for Stage 2
    network/ session/ sync/ storage/   ← Stage 2 (SessionManager, DioClient, SyncService)
    providers/               Riverpod wiring for DB + DAOs
    utils/                   dates, volume/1RM math, progressive-overload logic, UUIDs
  features/
    auth/                    ← Stage 2 (Google login UI + service)
    workout/                 data (DTOs/repos) · domain · presentation (Stage 3)
    nutrition/               data · domain · presentation (Stage 3)
    home/
  shared/                    theme + reusable widgets
test/                        pure-logic tests + in-memory Drift tests
```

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
  `DioClient` interceptor) — secure-storage keys are already reserved
  in `AppConstants` (`session_token`, `last_active_at`, `user_id`).

## Verified / not verified

Written against Drift 2.27 / Riverpod 2.6 APIs. This workspace had no
Flutter SDK, so `build_runner` codegen and `flutter test` could not be
executed here — run the commands above locally; codegen `--delete-conflicting-outputs`
regenerates `app_database.g.dart` + DAO mixins that are intentionally
not hand-written.
