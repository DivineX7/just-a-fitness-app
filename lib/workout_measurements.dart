import 'app_language.dart';
import 'exercise_tracking.dart';
import 'workout_data.dart';

typedef WorkoutSetValues = ({
  int? reps,
  double? weightKg,
  int? durationSeconds,
  double? distanceKm,
});

String workoutDecimalText(
  double? value, {
  AppLanguage language = AppLanguage.english,
}) {
  if (value == null) return '';
  final text = value.toString();
  final formatted = text.endsWith('.0')
      ? text.substring(0, text.length - 2)
      : text;
  return language == AppLanguage.german
      ? formatted.replaceFirst('.', ',')
      : formatted;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatWorkoutDate(
  DateTime value, {
  AppLanguage language = AppLanguage.english,
}) {
  final date = value.toLocal();
  if (language == AppLanguage.german) {
    final day = date.day.toString().padLeft(2, '0');
    final month = date.month.toString().padLeft(2, '0');
    return '$day.$month.${date.year}';
  }
  return '${_months[date.month - 1]} ${date.day}, ${date.year}';
}

String formatWorkoutDateTime(
  DateTime value, {
  AppLanguage language = AppLanguage.english,
}) {
  final date = value.toLocal();
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  final time = language.text('$hour:$minute', '$hour:$minute Uhr');
  return '${formatWorkoutDate(date, language: language)} · $time';
}

String formatWorkoutMeasurements({
  int? reps,
  double? weightKg,
  int? durationSeconds,
  double? distanceKm,
  ExerciseLoadMode loadMode = ExerciseLoadMode.external,
  bool weightFirst = false,
  AppLanguage language = AppLanguage.english,
}) {
  final unit = switch (loadMode) {
    ExerciseLoadMode.bodyweight => language.text(
      'kg added',
      'kg Zusatzgewicht',
    ),
    ExerciseLoadMode.assisted => language.text(
      'kg assistance',
      'kg Unterstützung',
    ),
    _ => 'kg',
  };
  final weight = weightKg == null
      ? null
      : '${workoutDecimalText(weightKg, language: language)} $unit';
  return [
    if (weightFirst) ?weight,
    if (reps != null) language.text('$reps reps', '$reps Wdh.'),
    if (durationSeconds != null) '$durationSeconds s',
    if (distanceKm != null)
      '${workoutDecimalText(distanceKm, language: language)} km',
    if (!weightFirst) ?weight,
  ].join(' · ');
}

String formatWorkoutSet(
  WorkoutSet set, {
  required ExerciseLoadMode loadMode,
  bool weightFirst = false,
  AppLanguage language = AppLanguage.english,
}) => formatWorkoutMeasurements(
  reps: set.reps,
  weightKg: set.weightKg,
  durationSeconds: set.durationSeconds,
  distanceKm: set.distanceKm,
  loadMode: loadMode,
  weightFirst: weightFirst,
  language: language,
);

Future<WorkoutSession> saveWorkoutSetValues(
  WorkoutStore store,
  String sessionId,
  String exerciseId,
  String setId,
  ExerciseTracking tracking,
  WorkoutSetValues values,
) => tracking.usesReps
    ? store.saveSet(
        sessionId,
        exerciseId,
        setId,
        reps: values.reps!,
        weightKg: values.weightKg,
      )
    : store.saveMeasuredSet(
        sessionId,
        exerciseId,
        setId,
        durationSeconds: values.durationSeconds!,
        distanceKm: values.distanceKm,
        weightKg: values.weightKg,
      );
