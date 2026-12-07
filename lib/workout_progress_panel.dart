import 'package:material_ui/material_ui.dart';

import 'workout_measurements.dart';
import 'workout_progress.dart';

class WorkoutProgressPanel extends StatelessWidget {
  const WorkoutProgressPanel({super.key, required this.progress});

  final WorkoutProgress progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = progress.overallPercent;
    final reference = progress.referenceWorkout;

    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Gesamtvergleich', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (percent != null && reference != null) ...[
              _PercentValue(
                value: percent,
                textStyle: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                progress.matchedExercises == 1
                    ? '1 vergleichbare Übung'
                    : 'Durchschnitt aus ${progress.matchedExercises} vergleichbaren Übungen',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                'Verglichen mit ${reference.name} vom '
                '${_localDateTime(reference.completedAt ?? reference.startedAt)}',
                style: theme.textTheme.bodySmall,
              ),
            ] else
              const Text('Noch kein vergleichbares Training'),
            const Divider(height: 24),
            _CountRow(
              label: 'Wiederholungen',
              total: progress.reps,
              delta: progress.repsDelta,
            ),
            _CountRow(
              label: 'Sätze',
              total: progress.sets,
              delta: progress.setsDelta,
            ),
            _CountRow(
              label: 'Übungen',
              total: progress.exercises,
              delta: progress.exercisesDelta,
            ),
          ],
        ),
      ),
    );
  }
}

class ExerciseProgressLabel extends StatelessWidget {
  const ExerciseProgressLabel({super.key, required this.change});

  final ExerciseProgress? change;

  @override
  Widget build(BuildContext context) {
    final comparison = change;
    if (comparison == null) return const SizedBox.shrink();

    final label = switch (comparison.metric) {
      WorkoutProgressMetric.volume => 'Trainingsvolumen',
      WorkoutProgressMetric.reps => 'Wiederholungen',
      WorkoutProgressMetric.duration => 'Dauer',
      WorkoutProgressMetric.distance => 'Strecke',
    };
    return _PercentValue(
      value: comparison.percent,
      label: label,
      textStyle: Theme.of(context).textTheme.labelLarge,
    );
  }
}

class _PercentValue extends StatelessWidget {
  const _PercentValue({
    required this.value,
    required this.textStyle,
    this.label,
  });

  final double value;
  final TextStyle? textStyle;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final rounded = double.parse(value.toStringAsFixed(1));
    final percentage =
        '${_sign(rounded)}${workoutDecimalText(rounded.abs())} %';
    return Text(
      label == null ? percentage : '$label · $percentage',
      style: textStyle?.copyWith(color: _changeColor(context, rounded)),
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow({
    required this.label,
    required this.total,
    required this.delta,
  });

  final String label;
  final int total;
  final int? delta;

  @override
  Widget build(BuildContext context) {
    final change = delta;
    final textStyle = Theme.of(context).textTheme.labelLarge;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(label),
          Wrap(
            spacing: 12,
            children: [
              Text('$total', style: textStyle),
              if (change != null)
                Text(
                  change == 0 ? '±0' : '${_sign(change)}${change.abs()}',
                  style: textStyle?.copyWith(
                    color: _changeColor(context, change),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

String _sign(num value) => value > 0 ? '+' : (value < 0 ? '−' : '');

Color? _changeColor(BuildContext context, num value) {
  final theme = Theme.of(context);
  if (value < 0) return theme.colorScheme.error;
  if (value == 0) return null;
  return theme.brightness == Brightness.dark
      ? const Color(0xff9ad4a9)
      : const Color(0xff205946);
}

String _localDateTime(DateTime timestamp) {
  final local = timestamp.toLocal();
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(local.day)}.${twoDigits(local.month)}.${local.year}'
      ' · ${twoDigits(local.hour)}:${twoDigits(local.minute)} Uhr';
}
