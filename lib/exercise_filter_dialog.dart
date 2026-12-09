import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'device_data.dart' show normalizeCatalogSearch;
import 'exercise_catalog.dart';
import 'exercise_catalog_details.dart';

Future<ExerciseFilters?> showExerciseFilterDialog(
  BuildContext context, {
  required ExerciseCatalog catalog,
  required ExerciseFilters filters,
}) => showDialog<ExerciseFilters>(
  context: context,
  builder: (_) => _ExerciseFilterDialog(catalog: catalog, filters: filters),
);

class _ExerciseFilterDialog extends StatefulWidget {
  const _ExerciseFilterDialog({required this.catalog, required this.filters});

  final ExerciseCatalog catalog;
  final ExerciseFilters filters;

  @override
  State<_ExerciseFilterDialog> createState() => _ExerciseFilterDialogState();
}

class _ExerciseFilterDialogState extends State<_ExerciseFilterDialog> {
  late String _muscle = widget.filters.muscle;
  late String _modality = widget.filters.modality;
  late String _equipment = widget.filters.equipment;
  late final _muscleKeys = widget.catalog.entries
      .expand((exercise) => exercise.details.primaryMuscles)
      .toSet();
  late final _equipmentKeys = widget.catalog.entries
      .expand((exercise) => exercise.details.equipment)
      .toSet();

  @override
  Widget build(BuildContext context) {
    final language = context.appLanguage;
    String muscleLabel(String key) =>
        exerciseMuscleLabel(key, language: language);
    String equipmentLabel(String key) =>
        exerciseEquipmentLabel(key, language: language);
    return AlertDialog(
      title: Text(context.t('Filter exercises', 'Übungen filtern')),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _field(
            title: context.t('Primary muscle', 'Hauptmuskel'),
            selected: _muscle,
            options: [
              ...exerciseMuscleGroupLabels.keys.map((key) => 'group:$key'),
              ..._sorted(_muscleKeys, muscleLabel),
            ],
            label: muscleLabel,
            onChanged: (key) => _muscle = key,
          ),
          const SizedBox(height: 12),
          _field(
            title: context.t('Training type', 'Trainingsart'),
            selected: _modality,
            options: exerciseModalityLabels.keys,
            label: (key) => exerciseModalityLabel(key, language: language)!,
            onChanged: (key) => _modality = key,
          ),
          const SizedBox(height: 12),
          _field(
            title: context.t('Equipment', 'Gerät'),
            selected: _equipment,
            options: _sorted(_equipmentKeys, equipmentLabel),
            label: equipmentLabel,
            onChanged: (key) => _equipment = key,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, const ExerciseFilters()),
          child: Text(context.t('Reset', 'Zurücksetzen')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            ExerciseFilters(
              muscle: _muscle,
              modality: _modality,
              equipment: _equipment,
            ),
          ),
          child: Text(context.t('Apply', 'Anwenden')),
        ),
      ],
    );
  }

  Widget _field({
    required String title,
    required String selected,
    required Iterable<String> options,
    required String Function(String) label,
    required ValueChanged<String> onChanged,
  }) => DropdownButtonFormField<String>(
    initialValue: selected,
    decoration: InputDecoration(labelText: title),
    isExpanded: true,
    items: [
      DropdownMenuItem(value: '', child: Text(context.t('All', 'Alle'))),
      for (final key in options)
        DropdownMenuItem(
          value: key,
          child: Text(label(key), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (value) => onChanged(value ?? ''),
  );
}

List<String> _sorted(Set<String> keys, String Function(String) label) =>
    keys.toList()..sort(
      (a, b) =>
          normalizeCatalogSearch(label(a))
              .compareTo(normalizeCatalogSearch(label(b))),
    );
