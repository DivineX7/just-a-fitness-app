import 'package:material_ui/material_ui.dart';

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
  late final _muscleOptions = [
    ...exerciseMuscleGroupLabels.keys.map((key) => 'group:$key'),
    ..._sorted(
      widget.catalog.entries.expand(
        (exercise) => exercise.details.primaryMuscles,
      ),
      exerciseMuscleLabel,
    ),
  ];
  late final _equipmentOptions = _sorted(
    widget.catalog.entries.expand((exercise) => exercise.details.equipment),
    exerciseEquipmentLabel,
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Übungen filtern'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _field(
          title: 'Hauptmuskel',
          selected: _muscle,
          options: _muscleOptions,
          label: exerciseMuscleLabel,
          onChanged: (key) => _muscle = key,
        ),
        const SizedBox(height: 12),
        _field(
          title: 'Trainingsart',
          selected: _modality,
          options: exerciseModalityLabels.keys,
          label: (key) => exerciseModalityLabels[key]!,
          onChanged: (key) => _modality = key,
        ),
        const SizedBox(height: 12),
        _field(
          title: 'Gerät oder Zubehör',
          selected: _equipment,
          options: _equipmentOptions,
          label: exerciseEquipmentLabel,
          onChanged: (key) => _equipment = key,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, const ExerciseFilters()),
        child: const Text('Zurücksetzen'),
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
        child: const Text('Anwenden'),
      ),
    ],
  );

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
      const DropdownMenuItem(value: '', child: Text('Alle')),
      for (final key in options)
        DropdownMenuItem(
          value: key,
          child: Text(label(key), overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (value) => onChanged(value ?? ''),
  );
}

List<String> _sorted(Iterable<String> keys, String Function(String) label) =>
    keys.toSet().toList()..sort(
      (a, b) =>
          normalizeCatalogSearch(label(a))
              .compareTo(normalizeCatalogSearch(label(b))),
    );
