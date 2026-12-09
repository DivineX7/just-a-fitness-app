import 'app_language.dart';

enum ExerciseTracking {
  weightReps('weight_reps'),
  bodyweightReps('bodyweight_reps'),
  time('time'),
  timeWeight('time_weight'),
  distanceTime('distance_time');

  const ExerciseTracking(this.key);

  final String key;

  bool get usesReps => this == weightReps || this == bodyweightReps;
  bool get usesDuration => !usesReps;
  bool get usesDistance => this == distanceTime;
  bool get usesWeight => usesReps || this == timeWeight;

  static ExerciseTracking fromKey(Object? key) {
    if (key == null) return weightReps;
    return values.firstWhere(
      (mode) => mode.key == key,
      orElse: () => throw const FormatException('Unknown tracking type.'),
    );
  }
}

enum ExerciseLoadMode {
  external,
  bodyweight,
  assisted,
  variable;

  String get key => name;

  String get weightLabel => weightLabelFor(AppLanguage.english);

  String weightLabelFor(AppLanguage language) => switch (this) {
    bodyweight => language.text('Added weight (kg)', 'Zusatzgewicht (kg)'),
    assisted => language.text('Assistance (kg)', 'Unterstützung (kg)'),
    external || variable => language.text('Weight (kg)', 'Gewicht (kg)'),
  };

  static ExerciseLoadMode fromKey(Object? key) {
    if (key == null) return external;
    return values.firstWhere(
      (mode) => mode.key == key,
      orElse: () => throw const FormatException('Unknown load type.'),
    );
  }
}
