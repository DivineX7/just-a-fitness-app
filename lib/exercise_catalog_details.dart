import 'app_language.dart';
import 'exercise_tracking.dart';

class CatalogExerciseDetails {
  const CatalogExerciseDetails({
    this.primaryMuscles = const [],
    this.secondaryMuscles = const [],
    this.primaryEquipment = const [],
    this.setupEquipment = const [],
    this.modality,
    this.difficulty,
    this.movementPattern,
    this.tracking = ExerciseTracking.weightReps,
    this.loadMode = ExerciseLoadMode.external,
  });

  final List<String> primaryMuscles;
  final List<String> secondaryMuscles;
  final List<String> primaryEquipment;
  final List<String> setupEquipment;
  final String? modality;
  final String? difficulty;
  final String? movementPattern;
  final ExerciseTracking tracking;
  final ExerciseLoadMode loadMode;

  factory CatalogExerciseDetails.fromJson(Object? value) {
    if (value == null) return const CatalogExerciseDetails();
    final map = value as Map<String, Object?>;
    List<String> ids(String key) =>
        List.unmodifiable((map[key] as List<Object?>).cast<String>());
    return CatalogExerciseDetails(
      primaryMuscles: ids('primaryMuscles'),
      secondaryMuscles: ids('secondaryMuscles'),
      primaryEquipment: ids('primaryEquipment'),
      setupEquipment: ids('setupEquipment'),
      modality: map['modality'] as String?,
      difficulty: map['difficulty'] as String?,
      movementPattern: map['movementPattern'] as String?,
      tracking: ExerciseTracking.fromKey(map['tracking']),
      loadMode: ExerciseLoadMode.fromKey(map['loadMode']),
    );
  }

  Iterable<String> get equipment => [...primaryEquipment, ...setupEquipment];

  Set<String> get primaryMuscleGroups => {
    for (final muscle in primaryMuscles) ?_muscleGroups[muscle],
  };
}

class ExerciseFilters {
  const ExerciseFilters({
    this.muscle = '',
    this.modality = '',
    this.equipment = '',
  });

  final String muscle;
  final String modality;
  final String equipment;

  int get count =>
      [muscle, modality, equipment].where((key) => key.isNotEmpty).length;
  bool get isEmpty => count == 0;

  bool matches(CatalogExerciseDetails details) {
    if (modality.isNotEmpty && details.modality != modality) return false;
    if (equipment.isNotEmpty && !details.equipment.contains(equipment)) {
      return false;
    }
    if (muscle.isEmpty) return true;
    if (muscle.startsWith('group:')) {
      return details.primaryMuscleGroups.contains(muscle.substring(6));
    }
    return details.primaryMuscles.contains(muscle);
  }
}

const exerciseModalityLabels = {
  'strength': 'Strength',
  'cardio': 'Cardio',
  'mobility': 'Mobility',
  'stretch': 'Stretching',
  'plyometric': 'Plyometrics',
  'balance': 'Balance',
};

const exerciseDifficultyLabels = {
  'beginner': 'Beginner',
  'intermediate': 'Intermediate',
  'advanced': 'Advanced',
};

const exerciseEquipmentLabels = {
  'ab_wheel': 'Ab wheel',
  'ankle_straps': 'Ankle straps',
  'barbell': 'Barbell',
  'battle_ropes': 'Battle ropes',
  'bodyweight': 'Bodyweight',
  'cable': 'Cable machine',
  'cable_tower': 'Cable tower',
  'cardio_machine': 'Cardio machine',
  'chair': 'Chair',
  'decline_bench': 'Decline bench',
  'dip_bars': 'Dip bars',
  'dumbbell': 'Dumbbells',
  'ez_bar': 'EZ bar',
  'flat_bench': 'Flat bench',
  'foam_roller': 'Foam roller',
  'incline_bench': 'Incline bench',
  'jump_rope': 'Jump rope',
  'kettlebell': 'Kettlebell',
  'lacrosse_ball': 'Lacrosse ball',
  'landmine': 'Landmine attachment',
  'machine': 'Strength machine',
  'mat': 'Mat',
  'medicine_ball': 'Medicine ball',
  'other': 'Other equipment',
  'parallettes': 'Parallettes',
  'plyo_box': 'Plyo box',
  'power_rack': 'Power rack',
  'preacher_bench': 'Preacher bench',
  'pullup_bar': 'Pull-up bar',
  'punching_bag': 'Punching bag',
  'resistance_band': 'Resistance band',
  'roman_chair': 'Roman chair',
  'sled': 'Weight sled',
  'sliders': 'Sliders',
  'smith_machine': 'Smith machine',
  'squat_rack': 'Squat rack',
  'suspension_trainer': 'Suspension trainer',
  'swiss_ball': 'Exercise ball',
  'trap_bar': 'Trap bar',
  'wall': 'Wall',
  'weight_plate': 'Weight plate',
};

const exerciseMuscleLabels = {
  'biceps_brachii': 'Biceps',
  'biceps_long_head': 'Long head of the biceps',
  'biceps_short_head': 'Short head of the biceps',
  'brachialis': 'Brachialis',
  'brachioradialis': 'Brachioradialis',
  'calves': 'Calves',
  'delt_anterior': 'Front deltoid',
  'delt_lateral': 'Side deltoid',
  'delt_posterior': 'Rear deltoid',
  'deltoid': 'Deltoid',
  'diaphragm': 'Diaphragm',
  'erector_spinae': 'Spinal erectors',
  'forearms': 'Forearms',
  'gastrocnemius': 'Gastrocnemius',
  'gluteus_maximus': 'Gluteus maximus',
  'gluteus_medius': 'Gluteus medius',
  'gluteus_minimus': 'Gluteus minimus',
  'hamstring_complex': 'Hamstrings',
  'hamstrings': 'Hamstrings',
  'hip_adductors': 'Hip adductors',
  'hip_flexors': 'Hip flexors',
  'latissimus_dorsi': 'Lats',
  'neck': 'Neck',
  'neck_extensors': 'Neck extensors',
  'neck_flexors': 'Neck flexors',
  'obliques': 'Obliques',
  'obliques_external': 'External obliques',
  'pecs_clavicular': 'Upper chest',
  'pecs_sternocostal': 'Sternocostal pectorals',
  'pectoralis_major': 'Pectoralis major',
  'pectoralis_minor': 'Pectoralis minor',
  'quadratus_lumborum': 'Quadratus lumborum',
  'quadriceps': 'Quadriceps',
  'rectus_abdominis': 'Rectus abdominis',
  'rectus_femoris': 'Rectus femoris',
  'rhomboids': 'Rhomboids',
  'rotator_cuff': 'Rotator cuff',
  'serratus_anterior': 'Serratus anterior',
  'soleus': 'Soleus',
  'teres_major': 'Teres major',
  'tibialis_anterior': 'Tibialis anterior',
  'transversus_abdominis': 'Transverse abdominis',
  'trapezius': 'Trapezius',
  'traps_lower': 'Lower trapezius',
  'traps_middle': 'Middle trapezius',
  'traps_upper': 'Upper trapezius',
  'triceps_brachii': 'Triceps',
  'triceps_lateral_head': 'Lateral head of the triceps',
  'triceps_long_head': 'Long head of the triceps',
  'wrist_extensors': 'Wrist extensors',
  'wrist_flexors': 'Wrist flexors',
};

const exerciseMuscleGroupLabels = {
  'chest': 'Chest',
  'back': 'Back',
  'shoulders': 'Shoulders',
  'arms': 'Arms',
  'core': 'Core',
  'legs': 'Legs',
  'glutes': 'Glutes',
  'neck': 'Neck',
};

const _groups = {
  'chest': [
    'pecs_clavicular',
    'pecs_sternocostal',
    'pectoralis_major',
    'pectoralis_minor',
    'serratus_anterior',
  ],
  'back': [
    'erector_spinae',
    'latissimus_dorsi',
    'quadratus_lumborum',
    'rhomboids',
    'teres_major',
    'trapezius',
    'traps_lower',
    'traps_middle',
    'traps_upper',
  ],
  'shoulders': [
    'delt_anterior',
    'delt_lateral',
    'delt_posterior',
    'deltoid',
    'rotator_cuff',
  ],
  'arms': [
    'biceps_brachii',
    'biceps_long_head',
    'biceps_short_head',
    'brachialis',
    'brachioradialis',
    'forearms',
    'triceps_brachii',
    'triceps_lateral_head',
    'triceps_long_head',
    'wrist_extensors',
    'wrist_flexors',
  ],
  'core': [
    'diaphragm',
    'obliques',
    'obliques_external',
    'rectus_abdominis',
    'transversus_abdominis',
  ],
  'legs': [
    'calves',
    'gastrocnemius',
    'hamstring_complex',
    'hamstrings',
    'hip_adductors',
    'hip_flexors',
    'quadriceps',
    'rectus_femoris',
    'soleus',
    'tibialis_anterior',
  ],
  'glutes': ['gluteus_maximus', 'gluteus_medius', 'gluteus_minimus'],
  'neck': ['neck', 'neck_extensors', 'neck_flexors'],
};

final _muscleGroups = {
  for (final group in _groups.entries)
    for (final muscle in group.value) muscle: group.key,
};

String? exerciseModalityLabel(
  String? key, {
  AppLanguage language = AppLanguage.english,
}) => language == AppLanguage.german
    ? _germanModalityLabels[key]
    : exerciseModalityLabels[key];

String? exerciseDifficultyLabel(
  String? key, {
  AppLanguage language = AppLanguage.english,
}) => language == AppLanguage.german
    ? _germanDifficultyLabels[key]
    : exerciseDifficultyLabels[key];

String exerciseMuscleLabel(
  String key, {
  AppLanguage language = AppLanguage.english,
}) {
  final german = language == AppLanguage.german;
  if (key.startsWith('group:')) {
    final group = key.substring(6);
    final labels = german
        ? _germanMuscleGroupLabels
        : exerciseMuscleGroupLabels;
    return labels[group] ?? group;
  }
  final labels = german ? _germanMuscleLabels : exerciseMuscleLabels;
  return labels[key] ?? key.replaceAll('_', ' ');
}

String exerciseEquipmentLabel(
  String key, {
  AppLanguage language = AppLanguage.english,
}) {
  final labels = language == AppLanguage.german
      ? _germanEquipmentLabels
      : exerciseEquipmentLabels;
  return labels[key] ?? key.replaceAll('_', ' ');
}

const _germanModalityLabels = {
  'strength': 'Kraft',
  'cardio': 'Ausdauer',
  'mobility': 'Mobilität',
  'stretch': 'Dehnen',
  'plyometric': 'Sprungkraft',
  'balance': 'Balance',
};

const _germanDifficultyLabels = {
  'beginner': 'Einsteiger',
  'intermediate': 'Mittel',
  'advanced': 'Fortgeschritten',
};

const _germanMuscleLabels = {
  'biceps_brachii': 'Bizeps',
  'biceps_long_head': 'Langer Bizepskopf',
  'biceps_short_head': 'Kurzer Bizepskopf',
  'brachialis': 'Oberarmbeuger',
  'brachioradialis': 'Oberarmspeichenmuskel',
  'calves': 'Wadenmuskeln',
  'delt_anterior': 'Vorderer Deltamuskel',
  'delt_lateral': 'Seitlicher Deltamuskel',
  'delt_posterior': 'Hinterer Deltamuskel',
  'deltoid': 'Deltamuskel',
  'diaphragm': 'Zwerchfell',
  'erector_spinae': 'Rückenstrecker',
  'forearms': 'Unterarmmuskeln',
  'gastrocnemius': 'Zwillingswadenmuskel',
  'gluteus_maximus': 'Großer Gesäßmuskel',
  'gluteus_medius': 'Mittlerer Gesäßmuskel',
  'gluteus_minimus': 'Kleiner Gesäßmuskel',
  'hamstring_complex': 'Hintere Oberschenkelmuskulatur',
  'hamstrings': 'Hintere Oberschenkelmuskulatur',
  'hip_adductors': 'Adduktoren',
  'hip_flexors': 'Hüftbeuger',
  'latissimus_dorsi': 'Breiter Rückenmuskel',
  'neck': 'Halsmuskulatur',
  'neck_extensors': 'Nackenstrecker',
  'neck_flexors': 'Halsbeuger',
  'obliques': 'Seitliche Bauchmuskeln',
  'obliques_external': 'Äußere schräge Bauchmuskeln',
  'pecs_clavicular': 'Oberer Brustmuskel',
  'pecs_sternocostal': 'Brustmuskel am Brustbein',
  'pectoralis_major': 'Großer Brustmuskel',
  'pectoralis_minor': 'Kleiner Brustmuskel',
  'quadratus_lumborum': 'Quadratischer Lendenmuskel',
  'quadriceps': 'Vordere Oberschenkelmuskulatur',
  'rectus_abdominis': 'Gerader Bauchmuskel',
  'rectus_femoris': 'Gerader Oberschenkelmuskel',
  'rhomboids': 'Rautenmuskeln',
  'rotator_cuff': 'Rotatorenmanschette',
  'serratus_anterior': 'Vorderer Sägemuskel',
  'soleus': 'Schollenmuskel',
  'teres_major': 'Großer Rundmuskel',
  'tibialis_anterior': 'Vorderer Schienbeinmuskel',
  'transversus_abdominis': 'Querer Bauchmuskel',
  'trapezius': 'Trapezmuskel',
  'traps_lower': 'Unterer Trapezmuskel',
  'traps_middle': 'Mittlerer Trapezmuskel',
  'traps_upper': 'Oberer Trapezmuskel',
  'triceps_brachii': 'Trizeps',
  'triceps_lateral_head': 'Seitlicher Trizepskopf',
  'triceps_long_head': 'Langer Trizepskopf',
  'wrist_extensors': 'Handgelenkstrecker',
  'wrist_flexors': 'Handgelenkbeuger',
};

const _germanMuscleGroupLabels = {
  'chest': 'Brust',
  'back': 'Rücken',
  'shoulders': 'Schultern',
  'arms': 'Arme',
  'core': 'Rumpf und Bauch',
  'legs': 'Beine',
  'glutes': 'Gesäß',
  'neck': 'Hals und Nacken',
};

const _germanEquipmentLabels = {
  'ab_wheel': 'Bauchroller',
  'ankle_straps': 'Fußschlaufen',
  'barbell': 'Langhantel',
  'battle_ropes': 'Trainingsseile',
  'bodyweight': 'Körpergewicht',
  'cable': 'Kabelzug',
  'cable_tower': 'Kabelturm',
  'cardio_machine': 'Ausdauergerät',
  'chair': 'Stuhl',
  'decline_bench': 'Negativbank',
  'dip_bars': 'Dip-Barren',
  'dumbbell': 'Kurzhanteln',
  'ez_bar': 'SZ-Stange',
  'flat_bench': 'Flachbank',
  'foam_roller': 'Faszienrolle',
  'incline_bench': 'Schrägbank',
  'jump_rope': 'Springseil',
  'kettlebell': 'Kettlebell',
  'lacrosse_ball': 'Massageball',
  'landmine': 'Landmine-Halterung',
  'machine': 'Kraftmaschine',
  'mat': 'Matte',
  'medicine_ball': 'Medizinball',
  'other': 'Sonstiges Gerät',
  'parallettes': 'Parallettes',
  'plyo_box': 'Sprungbox',
  'power_rack': 'Power Rack',
  'preacher_bench': 'Scottbank',
  'pullup_bar': 'Klimmzugstange',
  'punching_bag': 'Boxsack',
  'resistance_band': 'Widerstandsband',
  'roman_chair': 'Rückenstreckerbank',
  'sled': 'Gewichtsschlitten',
  'sliders': 'Gleitscheiben',
  'smith_machine': 'Multipresse',
  'squat_rack': 'Kniebeugenständer',
  'suspension_trainer': 'Schlingentrainer',
  'swiss_ball': 'Gymnastikball',
  'trap_bar': 'Trap Bar',
  'wall': 'Wand',
  'weight_plate': 'Hantelscheibe',
};

Iterable<String> exerciseEquipmentSearchLabels(String key) sync* {
  yield exerciseEquipmentLabel(key);
  if (_germanEquipmentLabels[key] case final legacy?) yield legacy;
}
