import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/sync/sync_service.dart';
import 'package:repbite/features/auth/presentation/providers/auth_controller.dart';

/// Authenticated landing surface (Stage 2 placeholder shell).
/// Stage 3 replaces the body with the real Home / Workout / Nutrition
/// tabs — session gating, sync status, photo queue and logout stay.
final class MainShell extends ConsumerWidget {
  const MainShell({super.key});

  String _phaseLabel(SyncPhase phase) => switch (phase) {
    SyncPhase.idle => 'Siap',
    SyncPhase.pushing => 'Mengunggah perubahan…',
    SyncPhase.uploadingPhotos => 'Menganalisis foto makanan…',
    SyncPhase.pulling => 'Mengunduh perubahan…',
    SyncPhase.done => 'Sinkron terakhir berhasil',
    SyncPhase.failed => 'Sinkron gagal — akan dicoba lagi',
    SyncPhase.skipped => 'Menunggu koneksi / sesi',
  };

  String _formatDateTime(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionStateProvider).value ?? SessionState.unknown();
    final syncService = ref.read(syncServiceProvider);
    final syncAsync = ref.watch(syncStatusProvider);
    final sync = syncAsync.value ?? syncService.current;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('RepBite'),
        actions: [
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).logout(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Selamat datang kembali', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            session.userId == null || session.userId!.isEmpty
                ? 'Mode offline aktif — semua data tersimpan di perangkat.'
                : 'Masuk sebagai ${session.userId} · mode offline aktif.',
          ),
          const SizedBox(height: 16),

          // ── Sync status card ─────────────────────────────────────────
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (sync.isSyncing)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.cloud_done_outlined, size: 18),
                      const SizedBox(width: 8),
                      Text(_phaseLabel(sync.phase), style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    sync.lastSyncAt == null
                        ? 'Belum pernah sinkron di sesi ini.'
                        : 'Terakhir: ${_formatDateTime(sync.lastSyncAt!)}',
                  ),
                  if (sync.lastError != null) ...[
                    const SizedBox(height: 4),
                    Text(sync.lastError!, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                  const SizedBox(height: 8),
                  StreamBuilder<int>(
                    stream: ref.read(nutritionDaoProvider).watchPendingPhotoCount(),
                    initialData: 0,
                    builder: (context, snapshot) {
                      final count = snapshot.data ?? 0;
                      return Text(
                        count == 0
                            ? 'Tidak ada foto menunggu analisis AI.'
                            : '$count foto menunggu koneksi untuk analisis AI.',
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: sync.isSyncing
                        ? null
                        : () => syncService.syncNow(trigger: 'main_shell_button'),
                    icon: const Icon(Icons.sync),
                    label: const Text('Sinkronkan sekarang'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Tahap 3 akan menambahkan: dasbor beranda, Active Workout '
                '(rest timer + badge progressive overload), grafik volume/1RM, '
                'dan dasbor nutrisi dengan preset 1-tap & foto AI.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
