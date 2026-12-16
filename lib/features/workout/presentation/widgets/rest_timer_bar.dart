import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/features/workout/presentation/providers/rest_timer_provider.dart';

/// Sticky rest countdown pinned to the bottom of ActiveWorkoutScreen.
/// Hidden while idle; turns into a "ready" prompt when finished.
final class RestTimerBar extends ConsumerWidget {
  const RestTimerBar({super.key});

  String _format(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(restTimerProvider);
    if (!timer.isActive) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final controller = ref.read(restTimerProvider.notifier);

    return Material(
      elevation: 8,
      color: timer.finished ? theme.colorScheme.primaryContainer : theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  timer.finished ? Icons.check_circle : Icons.timer_outlined,
                  color: timer.finished ? theme.colorScheme.primary : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        timer.finished
                            ? 'Istirahat selesai — lanjut set berikutnya!'
                            : 'Istirahat${timer.label == null ? '' : ' · ${timer.label}'}',
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        timer.finished ? 'Ketuk untuk menutup' : _format(timer.remaining),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: timer.finished ? theme.colorScheme.primary : null,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!timer.finished) ...[
                  IconButton(
                    tooltip: timer.running ? 'Jeda' : 'Lanjut',
                    icon: Icon(timer.running ? Icons.pause_circle_outline : Icons.play_circle_outline),
                    onPressed: timer.running ? controller.pause : controller.resume,
                  ),
                  TextButton(onPressed: () => controller.addSeconds(15), child: const Text('+15s')),
                  IconButton(tooltip: 'Lewati', icon: const Icon(Icons.skip_next), onPressed: controller.skip),
                ] else
                  IconButton(tooltip: 'Tutup', icon: const Icon(Icons.close), onPressed: controller.cancel),
              ],
            ),
            if (!timer.finished) ...[
              const SizedBox(height: 6),
              LinearProgressIndicator(value: timer.progress),
            ],
          ],
        ),
      ),
    );
  }
}
