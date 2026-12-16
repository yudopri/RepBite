import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/providers/app_providers.dart';
import 'package:repbite/core/session/session_manager.dart';
import 'package:repbite/core/sync/sync_service.dart';

final class HomeDashboardScreen extends ConsumerWidget {
  const HomeDashboardScreen({super.key, required this.onNavigate});

  final ValueChanged<int> onNavigate;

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
    final session =
        ref.watch(sessionStateProvider).value ?? const SessionState.unknown();
    final syncService = ref.read(syncServiceProvider);
    final syncAsync = ref.watch(syncStatusProvider);
    final sync = syncAsync.value ?? syncService.current;
    final theme = Theme.of(context);

    return ListView(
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
                    Expanded(
                        child: Text(_phaseLabel(sync.phase),
                            style: theme.textTheme.titleMedium)),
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
                  Text(sync.lastError!,
                      style: TextStyle(color: theme.colorScheme.error)),
                ],
                const SizedBox(height: 8),
                StreamBuilder<int>(
                  stream:
                      ref.read(nutritionDaoProvider).watchPendingPhotoCount(),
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
                      : () => syncService.syncNow(trigger: 'home_button'),
                  icon: const Icon(Icons.sync),
                  label: const Text('Sinkronkan sekarang'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text('Mulai aktivitas', style: theme.textTheme.titleLarge),
        const SizedBox(height: 8),
        _HomeActionCard(
          icon: Icons.fitness_center,
          title: 'Latihan',
          subtitle: 'Buka jadwal, mulai sesi, dan lihat progres.',
          onTap: () => onNavigate(1),
        ),
        _HomeActionCard(
          icon: Icons.restaurant,
          title: 'Nutrisi',
          subtitle: 'Catat makanan, target makro, dan foto makanan.',
          onTap: () => onNavigate(2),
        ),
      ],
    );
  }
}

final class _HomeActionCard extends StatelessWidget {
  const _HomeActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
