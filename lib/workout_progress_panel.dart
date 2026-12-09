import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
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
    final language = context.appLanguage;
    final referenceName = reference?.nameFor(language);
    final referenceDate = reference == null
        ? null
        : formatWorkoutDateTime(
            reference.completedAt ?? reference.startedAt,
            language: language,
          );

    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              language.text('Overall comparison', 'Gesamtvergleich'),
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (percent != null && reference != null) ...[
              _PercentValue(
                value: percent,
                textStyle: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                progress.matchedExercises == 1
                    ? language.text(
                        '1 comparable exercise',
                        '1 vergleichbare Übung',
                      )
                    : language.text(
                        'Average across ${progress.matchedExercises} comparable exercises',
                        'Durchschnitt aus ${progress.matchedExercises} vergleichbaren Übungen',
                      ),
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 4),
              Text(
                language.text(
                  'Compared with $referenceName on $referenceDate',
                  'Verglichen mit $referenceName vom $referenceDate',
                ),
                style: theme.textTheme.bodySmall,
              ),
            ] else
              Text(
                language.text(
                  'No comparable workout yet',
                  'Noch kein vergleichbares Training',
                ),
              ),
            const Divider(height: 24),
            _CountRow(
              label: language.text('Reps', 'Wiederholungen'),
              total: progress.reps,
              delta: progress.repsDelta,
            ),
            _CountRow(
              label: language.text('Sets', 'Sätze'),
              total: progress.sets,
              delta: progress.setsDelta,
            ),
            _CountRow(
              label: language.text('Exercises', 'Übungen'),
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
      WorkoutProgressMetric.volume => context.t(
        'Training volume',
        'Trainingsvolumen',
      ),
      WorkoutProgressMetric.reps => context.t('Reps', 'Wiederholungen'),
      WorkoutProgressMetric.duration => context.t('Duration', 'Dauer'),
      WorkoutProgressMetric.distance => context.t('Distance', 'Strecke'),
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
    final language = context.appLanguage;
    final number = workoutDecimalText(rounded.abs(), language: language);
    final percentage = '${_sign(rounded)}$number${language.text('%', ' %')}';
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
