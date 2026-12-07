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
  'strength': 'Kraft',
  'cardio': 'Ausdauer',
  'mobility': 'Mobilität',
  'stretch': 'Dehnen',
  'plyometric': 'Sprungkraft',
  'balance': 'Balance',
};

const exerciseDifficultyLabels = {
  'beginner': 'Einsteiger',
  'intermediate': 'Mittel',
  'advanced': 'Fortgeschritten',
};

const exerciseEquipmentLabels = {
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

const exerciseMuscleLabels = {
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

const exerciseMuscleGroupLabels = {
  'chest': 'Brust',
  'back': 'Rücken',
  'shoulders': 'Schultern',
  'arms': 'Arme',
  'core': 'Rumpf und Bauch',
  'legs': 'Beine',
  'glutes': 'Gesäß',
  'neck': 'Hals und Nacken',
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

String exerciseMuscleLabel(String key) => key.startsWith('group:')
    ? exerciseMuscleGroupLabels[key.substring(6)] ?? key.substring(6)
    : exerciseMuscleLabels[key] ?? key.replaceAll('_', ' ');

String exerciseEquipmentLabel(String key) =>
    exerciseEquipmentLabels[key] ?? key.replaceAll('_', ' ');
