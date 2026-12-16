import 'package:flutter/material.dart';
import 'package:repbite/core/database/app_database.dart';

/// One logged set: big steppers for weight/reps (no keyboard needed in
/// the gym), previous-session reference, and a complete toggle.
///
/// Step sizes: weight ±0.5 kg, reps ±1. Values clamp at 0 in the service.
final class SetRow extends StatelessWidget {
  const SetRow({
    super.key,
    required this.set,
    required this.onWeightChanged,
    required this.onRepsChanged,
    required this.onToggleCompleted,
  });

  final SetLog set;
  final ValueChanged<double> onWeightChanged;
  final ValueChanged<int> onRepsChanged;
  final ValueChanged<bool> onToggleCompleted;

  static String _fmtWeight(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completed = set.isCompleted;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      color: completed ? theme.colorScheme.primaryContainer.withOpacity(0.45) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            // Complete toggle
            IconButton(
              tooltip: completed ? 'Batalkan centang' : 'Tandai selesai',
              icon: Icon(
                completed ? Icons.check_circle : Icons.radio_button_unchecked,
                color: completed ? theme.colorScheme.primary : null,
              ),
              onPressed: () => onToggleCompleted(!completed),
            ),
            SizedBox(
              width: 44,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Set ${set.setIndex}', style: theme.textTheme.titleSmall),
                  if (set.previousReps != null)
                    Text(
                      'prev ${_fmtWeight(set.previousWeightKg ?? 0)}×${set.previousReps}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            // Weight stepper
            _Stepper(
              label: 'kg',
              valueLabel: _fmtWeight(set.weightKg),
              onDecrement: () => onWeightChanged(set.weightKg - 0.5),
              onIncrement: () => onWeightChanged(set.weightKg + 0.5),
            ),
            const SizedBox(width: 4),
            // Reps stepper
            _Stepper(
              label: 'rep',
              valueLabel: '${set.reps}',
              onDecrement: () => onRepsChanged(set.reps - 1),
              onIncrement: () => onRepsChanged(set.reps + 1),
            ),
          ],
        ),
      ),
    );
  }
}

final class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.valueLabel,
    required this.onDecrement,
    required this.onIncrement,
  });

  final String label;
  final String valueLabel;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Kurangi $label',
          icon: const Icon(Icons.remove_circle_outline),
          visualDensity: VisualDensity.compact,
          onPressed: onDecrement,
        ),
        SizedBox(
          width: 56,
          child: Column(
            children: [
              Text(
                valueLabel,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              Text(label, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Tambah $label',
          icon: const Icon(Icons.add_circle_outline),
          visualDensity: VisualDensity.compact,
          onPressed: onIncrement,
        ),
      ],
    );
  }
}
