import 'package:flutter_test/flutter_test.dart';
import 'package:repbite/core/utils/progressive_overload.dart';
import 'package:repbite/core/utils/volume_calculator.dart';

void main() {
  group('suggestNextLoad', () {
    test('empty history → none', () {
      final s = suggestNextLoad(
        previousSets: const [],
        targetRepsMin: 6,
        targetRepsMax: 10,
      );
      expect(s.type, OverloadSuggestionType.none);
    });

    test('all sets hit top of range → +2.5 kg at bottom of range', () {
      final s = suggestNextLoad(
        previousSets: const [
          (weightKg: 60.0, reps: 10),
          (weightKg: 60.0, reps: 11),
          (weightKg: 60.0, reps: 10),
        ],
        targetRepsMin: 6,
        targetRepsMax: 10,
      );
      expect(s.type, OverloadSuggestionType.increaseWeight);
      expect(s.suggestedWeightKg, 62.5);
      expect(s.suggestedReps, 6);
    });

    test('all sets in range, not all max → +1 rep on weakest set', () {
      final s = suggestNextLoad(
        previousSets: const [
          (weightKg: 60.0, reps: 10),
          (weightKg: 60.0, reps: 8),
          (weightKg: 60.0, reps: 9),
        ],
        targetRepsMin: 6,
        targetRepsMax: 10,
      );
      expect(s.type, OverloadSuggestionType.increaseReps);
      expect(s.suggestedWeightKg, 60.0);
      expect(s.suggestedReps, 9);
    });

    test('a set below minimum → repeat', () {
      final s = suggestNextLoad(
        previousSets: const [
          (weightKg: 60.0, reps: 10),
          (weightKg: 60.0, reps: 4),
        ],
        targetRepsMin: 6,
        targetRepsMax: 10,
      );
      expect(s.type, OverloadSuggestionType.repeat);
    });
  });

  group('volume & 1RM', () {
    test('total volume sums weight × reps', () {
      expect(
        totalVolumeKg(const [
          (weightKg: 60.0, reps: 10),
          (weightKg: 62.5, reps: 8),
        ]),
        1100.0,
      );
    });

    test('Epley 1RM: 100kg × 5 ≈ 116.67kg, single returns weight', () {
      expect(estimateOneRepMaxKg(100, 5), closeTo(116.67, 0.01));
      expect(estimateOneRepMaxKg(100, 1), 100);
      expect(estimateOneRepMaxKg(0, 5), 0);
    });
  });
}
