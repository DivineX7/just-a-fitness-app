import 'exercise_tracking.dart';
import 'workout_data.dart';

typedef WorkoutSetValues = ({
  int? reps,
  double? weightKg,
  int? durationSeconds,
  double? distanceKm,
});

String workoutDecimalText(double? value) {
  if (value == null) return '';
  final text = value.toString();
  final trimmed = text.endsWith('.0')
      ? text.substring(0, text.length - 2)
      : text;
  return trimmed.replaceFirst('.', ',');
}

String formatWorkoutMeasurements({
  int? reps,
  double? weightKg,
  int? durationSeconds,
  double? distanceKm,
  ExerciseLoadMode loadMode = ExerciseLoadMode.external,
  bool weightFirst = false,
}) {
  final unit = switch (loadMode) {
    ExerciseLoadMode.bodyweight => 'kg Zusatzgewicht',
    ExerciseLoadMode.assisted => 'kg Unterstützung',
    _ => 'kg',
  };
  final weight = weightKg == null
      ? null
      : '${workoutDecimalText(weightKg)} $unit';
  return [
    if (weightFirst) ?weight,
    if (reps != null) '$reps Wdh.',
    if (durationSeconds != null) '$durationSeconds s',
    if (distanceKm != null) '${workoutDecimalText(distanceKm)} km',
    if (!weightFirst) ?weight,
  ].join(' · ');
}

String formatWorkoutSet(
  WorkoutSet set, {
  required ExerciseLoadMode loadMode,
  bool weightFirst = false,
}) => formatWorkoutMeasurements(
  reps: set.reps,
  weightKg: set.weightKg,
  durationSeconds: set.durationSeconds,
  distanceKm: set.distanceKm,
  loadMode: loadMode,
  weightFirst: weightFirst,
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
