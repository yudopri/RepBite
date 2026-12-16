import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:repbite/core/constants/app_constants.dart';
import 'package:repbite/core/constants/db_constants.dart';
import 'package:repbite/core/database/app_database.dart';
import 'package:repbite/features/nutrition/presentation/providers/nutrition_providers.dart';

double _parseDouble(TextEditingController c) => double.parse(c.text.trim());

String? _validateNumber(String? raw, {bool mustBePositive = false}) {
  final value = double.tryParse(raw?.trim() ?? '');
  if (value == null || !value.isFinite) return 'Masukkan angka yang valid.';
  if (mustBePositive ? value <= 0 : value < 0) {
    return mustBePositive
        ? 'Nilai harus lebih dari 0.'
        : 'Nilai tidak boleh negatif.';
  }
  return null;
}

final class _NumField extends StatelessWidget {
  const _NumField({
    required this.label,
    required this.controller,
    this.suffix,
    this.mustBePositive = false,
  });
  final String label;
  final TextEditingController controller;
  final String? suffix;
  final bool mustBePositive;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: label, suffixText: suffix),
        validator: (value) =>
            _validateNumber(value, mustBePositive: mustBePositive),
      ),
    );
  }
}

final class _MealTypeField extends StatelessWidget {
  const _MealTypeField({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropdownButtonFormField<String>(
        value: value,
        decoration: const InputDecoration(labelText: 'Waktu makan'),
        items: MealType.values
            .map((m) =>
                DropdownMenuItem(value: m, child: Text(MealType.label(m))))
            .toList(),
        onChanged: (v) => onChanged(v ?? MealType.snack),
      ),
    );
  }
}

/// Manual food entry. When [preset] is given the form starts prefilled
/// from it (edit the portion/macros freely) and the log keeps the
/// preset link + usage tracking.
final class NutritionLogFormScreen extends ConsumerStatefulWidget {
  const NutritionLogFormScreen(
      {super.key, this.preset, required this.loggedAtDay});

  final FoodPreset? preset;
  final DateTime loggedAtDay;

  @override
  ConsumerState<NutritionLogFormScreen> createState() =>
      _NutritionLogFormState();
}

final class _NutritionLogFormState
    extends ConsumerState<NutritionLogFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.preset?.name ?? '');
  late final _grams =
      TextEditingController(text: '${widget.preset?.servingGrams ?? 100}');
  late final _kcal =
      TextEditingController(text: '${widget.preset?.caloriesKcal ?? 0}');
  late final _protein =
      TextEditingController(text: '${widget.preset?.proteinG ?? 0}');
  late final _carbs =
      TextEditingController(text: '${widget.preset?.carbsG ?? 0}');
  late final _fat = TextEditingController(text: '${widget.preset?.fatG ?? 0}');
  late String _mealType = widget.preset?.mealType ?? MealType.lunch;

  @override
  void dispose() {
    _name.dispose();
    _grams.dispose();
    _kcal.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final name = _name.text.trim();
    final grams = _parseDouble(_grams);
    final service = ref.read(nutritionServiceProvider);
    final preset = widget.preset;
    if (preset != null) {
      await service.logManual(
        name: name,
        mealType: _mealType,
        grams: grams,
        caloriesKcal: _parseDouble(_kcal),
        proteinG: _parseDouble(_protein),
        carbsG: _parseDouble(_carbs),
        fatG: _parseDouble(_fat),
        brand: preset.brand,
        source: NutritionSource.preset,
        foodPresetId: preset.id,
        loggedAt: widget.loggedAtDay,
      );
    } else {
      await service.logManual(
        name: name,
        mealType: _mealType,
        grams: grams,
        caloriesKcal: _parseDouble(_kcal),
        proteinG: _parseDouble(_protein),
        carbsG: _parseDouble(_carbs),
        fatG: _parseDouble(_fat),
        loggedAt: widget.loggedAtDay,
      );
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(
              widget.preset == null ? 'Catat manual' : 'Catat dari preset')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: widget.preset == null,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Nama makanan'),
              validator: (value) {
                final name = value?.trim() ?? '';
                if (name.isEmpty) {
                  return 'Nama makanan wajib diisi.';
                }
                if (name.length > 200) {
                  return 'Nama makanan maksimal 200 karakter.';
                }
                return null;
              },
            ),
            _MealTypeField(
                value: _mealType,
                onChanged: (v) => setState(() => _mealType = v)),
            _NumField(
                label: 'Gramasi',
                controller: _grams,
                suffix: 'g',
                mustBePositive: true),
            _NumField(label: 'Kalori', controller: _kcal, suffix: 'kkal'),
            _NumField(label: 'Protein', controller: _protein, suffix: 'g'),
            _NumField(label: 'Karbohidrat', controller: _carbs, suffix: 'g'),
            _NumField(label: 'Lemak', controller: _fat, suffix: 'g'),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Simpan (offline)'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Create/edit a 1-tap preset.
final class PresetFormScreen extends ConsumerStatefulWidget {
  const PresetFormScreen({super.key, this.existing});

  final FoodPreset? existing;

  @override
  ConsumerState<PresetFormScreen> createState() => _PresetFormState();
}

final class _PresetFormState extends ConsumerState<PresetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _brand = TextEditingController(text: widget.existing?.brand ?? '');
  late final _serving =
      TextEditingController(text: '${widget.existing?.servingGrams ?? 100}');
  late final _kcal =
      TextEditingController(text: '${widget.existing?.caloriesKcal ?? 0}');
  late final _protein =
      TextEditingController(text: '${widget.existing?.proteinG ?? 0}');
  late final _carbs =
      TextEditingController(text: '${widget.existing?.carbsG ?? 0}');
  late final _fat =
      TextEditingController(text: '${widget.existing?.fatG ?? 0}');
  late String _mealType = widget.existing?.mealType ?? MealType.lunch;

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _serving.dispose();
    _kcal.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final name = _name.text.trim();
    await ref.read(nutritionServiceProvider).savePreset(
          id: widget.existing?.id,
          name: name,
          brand: _brand.text.trim().isEmpty ? null : _brand.text.trim(),
          mealType: _mealType,
          servingGrams: _parseDouble(_serving),
          caloriesKcal: _parseDouble(_kcal),
          proteinG: _parseDouble(_protein),
          carbsG: _parseDouble(_carbs),
          fatG: _parseDouble(_fat),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.existing == null ? 'Preset baru' : 'Ubah preset')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              autofocus: widget.existing == null,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'Nama makanan'),
              validator: (value) {
                final name = value?.trim() ?? '';
                if (name.isEmpty) {
                  return 'Nama makanan wajib diisi.';
                }
                if (name.length > 120) {
                  return 'Nama preset maksimal 120 karakter.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextField(
                controller: _brand,
                decoration:
                    const InputDecoration(labelText: 'Merek (opsional)')),
            _MealTypeField(
                value: _mealType,
                onChanged: (v) => setState(() => _mealType = v)),
            _NumField(
                label: 'Gramasi per sajian',
                controller: _serving,
                suffix: 'g',
                mustBePositive: true),
            _NumField(
                label: 'Kalori per sajian', controller: _kcal, suffix: 'kkal'),
            _NumField(
                label: 'Protein per sajian', controller: _protein, suffix: 'g'),
            _NumField(
                label: 'Karbohidrat per sajian',
                controller: _carbs,
                suffix: 'g'),
            _NumField(label: 'Lemak per sajian', controller: _fat, suffix: 'g'),
            const SizedBox(height: 24),
            FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text('Simpan preset')),
          ],
        ),
      ),
    );
  }
}

/// Daily calorie/macro targets editor (dashboard progress denominators).
final class DailyTargetFormScreen extends ConsumerStatefulWidget {
  const DailyTargetFormScreen({super.key, this.existing});

  final DailyTarget? existing;

  @override
  ConsumerState<DailyTargetFormScreen> createState() => _DailyTargetFormState();
}

final class _DailyTargetFormState extends ConsumerState<DailyTargetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _kcal = TextEditingController(
    text:
        '${widget.existing?.caloriesKcal ?? AppConstants.defaultDailyCaloriesKcal}',
  );
  late final _protein = TextEditingController(
    text: '${widget.existing?.proteinG ?? AppConstants.defaultDailyProteinG}',
  );
  late final _carbs = TextEditingController(
    text: '${widget.existing?.carbsG ?? AppConstants.defaultDailyCarbsG}',
  );
  late final _fat = TextEditingController(
    text: '${widget.existing?.fatG ?? AppConstants.defaultDailyFatG}',
  );

  @override
  void dispose() {
    _kcal.dispose();
    _protein.dispose();
    _carbs.dispose();
    _fat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    await ref.read(nutritionServiceProvider).saveDailyTarget(
          caloriesKcal: _parseDouble(_kcal),
          proteinG: _parseDouble(_protein),
          carbsG: _parseDouble(_carbs),
          fatG: _parseDouble(_fat),
        );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Target harian')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _NumField(
                label: 'Kalori',
                controller: _kcal,
                suffix: 'kkal',
                mustBePositive: true),
            _NumField(label: 'Protein', controller: _protein, suffix: 'g'),
            _NumField(label: 'Karbohidrat', controller: _carbs, suffix: 'g'),
            _NumField(label: 'Lemak', controller: _fat, suffix: 'g'),
            const SizedBox(height: 24),
            FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text('Simpan target')),
          ],
        ),
      ),
    );
  }
}
