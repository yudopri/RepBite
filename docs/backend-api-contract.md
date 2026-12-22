# RepBite Backend API Contract (Flutter client ↔ Golang VPS)

Kontrak yang diimplementasikan client di Tahap 2. Server Golang harus
memenuhi bentuk ini; client toleran terhadap beberapa alias kunci
(`token`/`access_token`, `calories`/`calories_kcal`, dsb — lihat
`lib/core/sync/sync_mappers.dart` dan `lib/features/auth/data/auth_models.dart`).

## Konvensi umum

- Base URL dari `--dart-define=BASE_URL=...` (tanpa trailing slash).
- Semua request terproteksi memakai `Authorization: Bearer <session_token>`,
  kecuali `POST /api/auth/google` (`skipAuth`).
- **HTTP 401 pada endpoint terproteksi = sesi mati.** Client langsung
  menghapus sesi lokal dan mengarahkan ke login Google. Tidak ada refresh token.
- Waktu: ISO-8601 UTC (`2026-12-16T10:00:00Z`). Client mengirim semua
  `DateTime` sebagai UTC. `updated_at` adalah jam **last-write-wins** —
  server **tidak boleh** menimpanya dengan waktu server saat push;
  simpan persis nilai dari client.
- Error body BE terdeploy: `{"error": "<kode mesin>", "message": "<pesan manusia>"}` — mis. `{"error":"invalid_token","message":"Google ID token tidak valid atau sudah kedaluwarsa."}`. Client membaca `message` lebih dulu, lalu fallback ke `error` untuk bentuk lama `{"error": "<pesan manusia>"}`.
- Row soft-delete dikirim sebagai row biasa dengan `"is_deleted": true` —
  jangan hard-delete di server saat sync (client menyimpan tombstone).

## 1. Login Google

`POST /api/auth/google` (tanpa Authorization)

Request:
```json
{ "id_token": "<GoogleSignIn idToken>" }
```

Response `200`:
```json
{
  "session_token": "<opaque token, simpan di DB server per user>",
  "user": { "id": "uuid", "email": "a@b.c", "name": "Nama", "picture_url": "https://..." }
}
```

Server memverifikasi `id_token` terhadap audience Web client ID
(`GOOGLE_WEB_CLIENT_ID`). Token Google tidak valid → `401 {"error": "..."}`.
Client juga menerima bentuk tanpa `user` (`{"session_token","expires_at"}`)
untuk kompatibilitas dengan backend yang belum mengirim profil.

Client sesudahnya: simpan `session_token` + `user.id` + `last_active_at=now`
di secure storage (`SessionManager.saveSession`).

## 2. Push perubahan lokal

`POST /api/sync/push` (Bearer)

Request — satu batch, dikelompokkan per tabel (urutan parent→child dijaga client):

```json
{
  "splits":          [{ "id", "name", "description", "is_active", "sort_order", "created_at", "updated_at", "is_deleted" }],
  "workout_days":    [{ "id", "split_id", "name", "notes", "weekday", "color_hex", "sort_order", ... }],
  "exercises":       [{ "id", "workout_day_id", "name", "muscle_group", "notes", "target_sets", "target_reps_min", "target_reps_max", "target_weight_kg", "weight_increment_kg", "rest_seconds", "sort_order", ... }],
  "workout_sessions":[{ "id", "workout_day_id", "title_snapshot", "notes", "started_at", "finished_at", "status", "total_volume_kg", ... }],
  "set_logs":        [{ "id", "session_id", "exercise_id", "exercise_name_snapshot", "exercise_sort_order", "set_index", "weight_kg", "reps", "previous_weight_kg", "previous_reps", "is_completed", "is_warmup", "rpe", "rest_seconds", "completed_at", ... }],
  "food_presets":    [{ "id", "name", "brand", "meal_type", "category", "notes", "serving_grams", "calories_kcal", "protein_g", "carbs_g", "fat_g", "usage_count", "last_used_at", ... }],
  "nutrition_logs":  [{ "id", "logged_at", "meal_type", "source", "food_preset_id", "name", "brand", "notes", "grams", "calories_kcal", "protein_g", "carbs_g", "fat_g", "remote_image_url", "ai_confidence", "sync_status", ... }],
  "daily_targets":   [{ "id", "calories_kcal", "protein_g", "carbs_g", "fat_g", ... }]
}
```

Catatan:

- `...` = selalu `id`, `created_at`, `updated_at`, `is_deleted`.
- `nutrition_logs` yang dikirim push hanya yang **bukan** foto pending
  (`sync_status ∈ {pending, failed}` manual/preset + tombstone).
  Foto pending tidak pernah masuk push JSON — lewat endpoint foto.
- `local_image_path` tidak pernah dikirim (path perangkat).

Response `200` — id yang diterima per tabel (client menandai hanya ini sebagai synced):

```json
{ "accepted": { "splits": ["<id>"], "workout_days": [], "...": [] } }
```

Bila `accepted` absen sama sekali, client menganggap seluruh batch diterima
(fallback dev). Upsert di server berdasarkan `id`; konflik LWW memakai `updated_at` client.

## 3. Upload foto + analisis AI

`POST /api/nutrition/analyze-photo` (Bearer, `multipart/form-data`)

Fields:

| Field | Isi |
|---|---|
| `image` (client juga mengirim salinan yang sama sebagai `photo`) | file JPEG hasil kompres client (maks 800×800, quality 75). BE ter-deploy membaca field `image` dan menolak `400 invalid_multipart` bila hanya `photo` yang dikirim — karena itu client mengirim keduanya. |
| `log_id` | UUID row `nutrition_logs` lokal |
| `logged_at` | ISO-8601 UTC waktu makan |
| `meal_type` | `breakfast|lunch|dinner|snack` |

Response `201` dari BE ter-deploy berbentuk multi-item (bukan flat):

```json
{
  "logs": [ { "id": "<server-uuid>", "logged_at": "...", "meal_type": "lunch",
              "food_name": "nasi putih", "estimasi_gram": 150, "kalori_kkal": 195,
              "protein_g": 4.3, "karbohidrat_g": 42.8, "lemak_g": 0.5,
              "source": "photo_ai", "preset_id": null,
              "photo_analysis": { "items": [ { "nama_makanan": "nasi putih", "...": "..." } ],
                                  "total": { "estimasi_gram": 435, "kalori_kkal": 927,
                                             "protein_g": 50.3, "karbohidrat_g": 69.3, "lemak_g": 49 } } } ],
  "items": [ { "nama_makanan": "nasi putih", "estimasi_gram": 150, "kalori_kkal": 195, "...": "..." } ],
  "total": { "estimasi_gram": 435, "kalori_kkal": 927, "protein_g": 50.3, "karbohidrat_g": 69.3, "lemak_g": 49 }
}
```

Artinya BE membuat **row `nutrition_logs` sendiri per item** (id server baru;
`log_id` dari client diabaikan). Client karena itu **tidak** menimpa row lokal
dengan makro agregat — row placeholder lokal dipensiunkan (soft-delete +
synced tanpa tombstone push) dan row-row server diambil lewat pull pada siklus
yang sama, supaya makro tidak terhitung ganda dan retry tidak membuat duplikat.
Bentuk datar lama (`{name, calories_kcal, carbs_g, ...}`) tetap didukung parser
client untuk kompatibilitas. Response tanpa nama makanan yang usable dianggap
gagal → row tetap `pending_photo` dan di-retry siklus berikutnya. Gagal
jaringan/5xx pada satu foto tidak menggagalkan foto lain dalam antrean.

## 4. Pull perubahan server

`GET /api/sync/pull?since=<ISO-8601>&limit=50` (Bearer; `since` kosong = full pull pertama)

Response `200`:

```json
{
  "server_time": "2026-12-16T10:00:00Z",
  "changes": {
    "splits": [ /* row lengkap sama seperti format push, termasuk tombstone */ ],
    "workout_days": [], "exercises": [], "workout_sessions": [],
    "set_logs": [], "food_presets": [], "nutrition_logs": [], "daily_targets": []
  }
}
```

Aturan client saat menerapkan pull (LWW per row):

- Row baru → insert sebagai synced.
- Row ada → timpa **hanya bila** `updated_at` server > lokal (sama persis = abaikan).
- Row `nutrition_logs` yang ID-nya sedang `pending_photo` di perangkat tidak pernah ditimpa echo server.
- `server_time` disimpan client sebagai kursor `since` berikutnya (secure storage).
- `limit` adalah batas per tabel; bila server punya lebih, kursor tetap `server_time`
  yang dikembalikan server — pastikan server_time hanya maju bila semua tabel sudah terkirim
  (atau kirim per-tabel cursor di iterasi berikutnya bila diperlukan).

## Urutan siklus sync client

`push JSON → upload foto antrean → pull` (sekali per pemicu: manual, login,
app-resume, atau connectivity kembali online). Single-flight: pemicu bersamaan
digabung menjadi satu siklus. Offline/tanpa token → siklus di-skip tanpa network call.
