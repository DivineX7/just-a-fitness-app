import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'backup_page.dart';
import 'backup_service.dart';
import 'custom_exercise_form.dart';
import 'device_data.dart';
import 'device_form.dart';
import 'device_photo.dart';
import 'exercise_catalog.dart';
import 'exercise_catalog_credits.dart';
import 'exercise_catalog_details.dart';
import 'exercise_filter_dialog.dart';
import 'training_page.dart';
import 'training_plan_data.dart';
import 'training_plans_page.dart';
import 'workout_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final languageStore = AppLanguageStore();
  var language = AppLanguage.german;
  try {
    language = await languageStore.load();
  } on IOException {
    // The German default keeps the app usable if preferences cannot be read.
  } on FormatException {
    // Corrupt preferences fall back to German as well.
  }
  try {
    await ExerciseCatalog.load();
  } catch (_) {
    // The catalog screen can retry if the bundled assets could not be loaded.
  }
  runApp(
    FitnessApp(
      store: DeviceStore(),
      initialLanguage: language,
      languageStore: languageStore,
    ),
  );
}

class FitnessApp extends StatefulWidget {
  const FitnessApp({
    super.key,
    required this.store,
    this.planStore,
    this.workoutStore,
    this.initialLanguage = AppLanguage.german,
    this.languageStore,
  });

  final DeviceStore store;
  final TrainingPlanStore? planStore;
  final WorkoutStore? workoutStore;
  final AppLanguage initialLanguage;
  final AppLanguageStore? languageStore;

  @override
  State<FitnessApp> createState() => _FitnessAppState();
}

class _FitnessAppState extends State<FitnessApp> {
  late AppLanguage _language = widget.initialLanguage;
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  void _changeLanguage(AppLanguage language) {
    if (_language == language) return;
    setState(() => _language = language);
    unawaited(_saveLanguage(language));
  }

  Future<void> _saveLanguage(AppLanguage language) async {
    try {
      await widget.languageStore?.save(language);
    } catch (_) {
      if (!mounted || _language != language) return;
      _messenger.currentState?.showSnackBar(
        SnackBar(
          content: Text(
            language.text(
              'Could not save your language preference.',
              'Die Spracheinstellung konnte nicht gespeichert werden.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(seedColor: const Color(0xff205946));
    return MaterialApp(
      title: 'Just Workout',
      locale: Locale(_language.code),
      supportedLocales: const [Locale('de'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      scaffoldMessengerKey: _messenger,
      builder: (context, child) =>
          AppLanguageScope(onChanged: _changeLanguage, child: child!),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: colors,
        materialTapTargetSize: MaterialTapTargetSize.padded,
        appBarTheme: AppBarThemeData(
          backgroundColor: colors.surface,
          foregroundColor: colors.onSurface,
          systemOverlayStyle: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            statusBarIconBrightness: Brightness.dark,
            statusBarBrightness: Brightness.light,
          ),
        ),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: _FitnessHome(
        store: widget.store,
        planStore: widget.planStore,
        workoutStore: widget.workoutStore,
      ),
    );
  }
}

class _FitnessHome extends StatefulWidget {
  const _FitnessHome({required this.store, this.planStore, this.workoutStore});

  final DeviceStore store;
  final TrainingPlanStore? planStore;
  final WorkoutStore? workoutStore;

  @override
  State<_FitnessHome> createState() => _FitnessHomeState();
}

class _FitnessHomeState extends State<_FitnessHome> {
  late final _planStore = widget.planStore ?? TrainingPlanStore();
  late final _workoutStore = widget.workoutStore ?? WorkoutStore();
  late final _backupService = BackupService();
  int _destination = 0;
  int _deviceRevision = 0;
  int _restoreRevision = 0;

  Future<PlanExerciseSource?> _selectExercise(
    BuildContext context, {
    PlanExerciseSource? replacementSource,
  }) {
    return Navigator.of(context).push<PlanExerciseSource>(
      MaterialPageRoute(
        builder: (_) => CatalogPage(
          store: widget.store,
          pickSource: true,
          replacementSource: replacementSource,
          onDeviceAdded: () {
            if (mounted) setState(() => _deviceRevision++);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      TrainingPage(
        key: ValueKey(('training', _restoreRevision)),
        planStore: _planStore,
        workoutStore: _workoutStore,
        deviceStore: widget.store,
        selectExercise: _selectExercise,
        selectReplacement: (context, source) =>
            _selectExercise(context, replacementSource: source),
        openPlans: () => setState(() => _destination = 1),
        visible: _destination == 0,
      ),
      TrainingPlansPage(
        key: ValueKey(('plans', _restoreRevision)),
        store: _planStore,
        selectExercise: _selectExercise,
        visible: _destination == 1,
      ),
      CatalogPage(store: widget.store, deviceRevision: _deviceRevision),
      BackupPage(
        service: _backupService,
        onImported: () => setState(() {
          _deviceRevision++;
          _restoreRevision++;
        }),
      ),
    ];
    return Scaffold(
      body: IndexedStack(
        index: _destination,
        children: [
          for (final (index, page) in pages.indexed)
            TickerMode(enabled: index == _destination, child: page),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _destination,
        onDestinationSelected: (index) => setState(() => _destination = index),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.play_circle_outline_rounded),
            selectedIcon: const Icon(Icons.play_circle_fill_rounded),
            label: context.t('Workout', 'Training'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_today_outlined),
            selectedIcon: const Icon(Icons.calendar_month_rounded),
            label: context.t('Plans', 'Pläne'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.fitness_center_rounded),
            label: context.t('Catalog', 'Katalog'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.save_outlined),
            selectedIcon: const Icon(Icons.save_rounded),
            label: context.t('Backup', 'Sicherung'),
          ),
        ],
      ),
    );
  }
}

class CatalogPage extends StatefulWidget {
  const CatalogPage({
    super.key,
    required this.store,
    this.pickSource = false,
    this.deviceRevision = 0,
    this.onDeviceAdded,
    this.replacementSource,
  });

  final DeviceStore store;
  final bool pickSource;
  final int deviceRevision;
  final VoidCallback? onDeviceAdded;
  final PlanExerciseSource? replacementSource;

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  final _search = TextEditingController();
  final _resultsScroll = ScrollController();
  final _photoPicker = DevicePhotoPicker();
  List<StudioDevice> _devices = [];
  Map<String, CustomExercise> _customExercises = {};
  ExerciseCatalog? _catalog;
  ExerciseFilters _filters = const ExerciseFilters();
  bool _loading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void didUpdateWidget(CatalogPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.deviceRevision != oldWidget.deviceRevision) {
      _loading = true;
      _loadFailed = false;
      _initialize(recoverPhoto: false);
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _resultsScroll.dispose();
    super.dispose();
  }

  void _updateSearch() {
    if (_resultsScroll.hasClients && _resultsScroll.offset != 0) {
      _resultsScroll.jumpTo(0);
    }
    setState(() {});
  }

  void _applyFilters(ExerciseFilters filters) {
    _filters = filters;
    _updateSearch();
  }

  Future<void> _openFilters() async {
    final catalog = _catalog;
    if (catalog == null) return;
    final result = await showExerciseFilterDialog(
      context,
      catalog: catalog,
      filters: _filters,
    );
    if (mounted && result != null) _applyFilters(result);
  }

  Widget _filterControls() => Wrap(
    spacing: 8,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      OutlinedButton.icon(
        onPressed: _openFilters,
        icon: const Icon(Icons.tune_rounded),
        label: Text(_filters.isEmpty ? 'Filter' : 'Filter (${_filters.count})'),
      ),
      if (_filters.muscle.isNotEmpty)
        InputChip(
          label: Text(
            exerciseMuscleLabel(_filters.muscle, language: context.appLanguage),
          ),
          onDeleted: () => _applyFilters(
            ExerciseFilters(
              modality: _filters.modality,
              equipment: _filters.equipment,
            ),
          ),
        ),
      if (_filters.modality.isNotEmpty)
        InputChip(
          label: Text(
            exerciseModalityLabel(
              _filters.modality,
              language: context.appLanguage,
            )!,
          ),
          onDeleted: () => _applyFilters(
            ExerciseFilters(
              muscle: _filters.muscle,
              equipment: _filters.equipment,
            ),
          ),
        ),
      if (_filters.equipment.isNotEmpty)
        InputChip(
          label: Text(
            exerciseEquipmentLabel(
              _filters.equipment,
              language: context.appLanguage,
            ),
          ),
          onDeleted: () => _applyFilters(
            ExerciseFilters(
              muscle: _filters.muscle,
              modality: _filters.modality,
            ),
          ),
        ),
    ],
  );

  Future<void> _initialize({bool recoverPhoto = true}) async {
    final revision = widget.deviceRevision;
    try {
      final catalog = await ExerciseCatalog.load();
      if (!mounted || revision != widget.deviceRevision) return;
      _catalog = catalog;
      final devicesRequest = widget.store.load();
      final customExercisesRequest = widget.store.loadCustomExercises();
      final (devices, customExercises) = await (
        devicesRequest,
        customExercisesRequest,
      ).wait;
      if (!mounted || revision != widget.deviceRevision) return;
      final recovered = recoverPhoto && !widget.pickSource
          ? await _recoverPhoto()
          : null;
      if (!mounted || revision != widget.deviceRevision) return;
      setState(() {
        _devices = devices;
        _customExercises = {
          for (final entry in customExercises) entry.id: entry,
        };
        _loading = false;
        _loadFailed = false;
      });
      if (recovered != null) {
        final device = devices
            .where((entry) => entry.id == recovered.deviceId)
            .firstOrNull;
        if (recovered.deviceId == null || device != null) {
          await _createDevice(photo: recovered.bytes, existingDevice: device);
        }
      }
    } catch (_) {
      if (!mounted || revision != widget.deviceRevision) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<RecoveredDevicePhoto?> _recoverPhoto() async {
    try {
      return await _photoPicker.recoverLostPhoto();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.t(
                'Could not load the device photo.',
                'Das Gerätefoto konnte nicht geladen werden.',
              ),
            ),
          ),
        );
      }
      return null;
    }
  }

  Future<void> _createDevice({
    CatalogExercise? exercise,
    Uint8List? photo,
    StudioDevice? existingDevice,
  }) async {
    final device = await Navigator.of(context).push<StudioDevice>(
      MaterialPageRoute(
        builder: (_) => DeviceForm(
          store: widget.store,
          photoPicker: _photoPicker,
          catalog: _catalog,
          exerciseId: exercise?.id,
          initialPhoto: photo,
          existingDevice: existingDevice,
          initialName: exercise == null && photo == null
              ? _search.text.trim()
              : '',
        ),
      ),
    );
    if (!mounted || device == null) return;
    if (existingDevice?.photoPath case final path?) {
      final provider = FileImage(File(path));
      await Future.wait([
        provider.evict(),
        ResizeImage.resizeIfNeeded(96, null, provider).evict(),
      ]);
      if (!mounted) return;
    }
    setState(() {
      _devices = existingDevice == null
          ? [..._devices, device]
          : [
              for (final entry in _devices)
                if (entry.id == device.id) device else entry,
            ];
    });
    widget.onDeviceAdded?.call();
    if (widget.pickSource && existingDevice == null) {
      await _selectDevice(device);
      return;
    }
    if (existingDevice == null) {
      _search.clear();
      _updateSearch();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.t('Saved ${device.name}.', '${device.name} gespeichert.'),
        ),
      ),
    );
  }

  Future<void> _saveCustomExercise({CustomExercise? existingExercise}) async {
    final exercise = await Navigator.of(context).push<CustomExercise>(
      MaterialPageRoute(
        builder: (_) => CustomExerciseForm(
          store: widget.store,
          initialName: _search.text.trim(),
          existingExercise: existingExercise,
        ),
      ),
    );
    if (!mounted || exercise == null) return;
    setState(() => _customExercises[exercise.id] = exercise);
    widget.onDeviceAdded?.call();
    if (widget.pickSource && existingExercise == null) {
      _selectExercise(exercise.asCatalogExercise());
      return;
    }
    if (existingExercise == null) {
      _search.clear();
      _updateSearch();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.t('Saved ${exercise.name}.', '${exercise.name} gespeichert.'),
        ),
      ),
    );
  }

  void _selectExercise(CatalogExercise exercise) {
    Navigator.of(context).pop(
      PlanExerciseSource(
        name: exercise.displayName,
        exerciseId: exercise.id,
        tracking: exercise.details.tracking,
        loadMode: exercise.details.loadMode,
      ),
    );
  }

  Future<void> _selectDevice(
    StudioDevice device, {
    CatalogExercise? suggestion,
  }) async {
    final matches = _matchingDeviceExercises(device).toList();
    final exercises = matches.isEmpty
        ? _deviceExercises(device).toList()
        : matches;
    CatalogExercise? exercise = suggestion;
    if (exercise == null && exercises.length > 1) {
      exercise = await showModalBottomSheet<CatalogExercise>(
        context: context,
        useSafeArea: true,
        showDragHandle: true,
        builder: (context) => SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  context.t(
                    'Choose an exercise for this device',
                    'Übung am Gerät wählen',
                  ),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              for (final entry in exercises)
                ListTile(
                  title: Text(entry.nameFor(context.appLanguage)),
                  subtitle: Text(device.name),
                  onTap: () => Navigator.pop(context, entry),
                ),
            ],
          ),
        ),
      );
      if (!mounted || exercise == null) return;
    }
    exercise ??= exercises.firstOrNull;
    final details = exercise?.details ?? const CatalogExerciseDetails();
    Navigator.of(context).pop(
      PlanExerciseSource(
        name: exercise != null && device.exerciseIds.length > 1
            ? '${exercise.displayName} · ${device.name}'
            : device.name,
        deviceId: device.id,
        exerciseId: exercise?.id ?? device.exerciseId,
        tracking: details.tracking,
        loadMode: details.loadMode,
      ),
    );
  }

  void _showExercise(CatalogExercise exercise) {
    final images = _catalog?.imagesFor(exercise) ?? const <CatalogImage>[];
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        top: false,
        child: FractionallySizedBox(
          heightFactor: 0.84,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            children: [
              Text(
                exercise.nameFor(context.appLanguage),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Text(exercise.equipmentFor(context.appLanguage)),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  if (widget.pickSource) {
                    _selectExercise(exercise);
                  } else {
                    _createDevice(exercise: exercise);
                  }
                },
                icon: const Icon(Icons.add),
                label: Text(
                  widget.pickSource
                      ? context.t('Select exercise', 'Übung auswählen')
                      : context.t(
                          'Add a custom device',
                          'Eigenes Gerät hinzufügen',
                        ),
                ),
              ),
              const SizedBox(height: 20),
              if (images.isEmpty)
                Text(
                  context.t(
                    'This exercise has no catalog image yet.',
                    'Für diese Übung gibt es noch kein Katalogbild.',
                  ),
                ),
              for (final (index, image) in images.indexed) ...[
                if (image.isMuscleMap) ...[
                  Text(
                    context.t('Muscle diagram', 'Muskelgrafik'),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                ],
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    image.asset,
                    height: 240,
                    fit: BoxFit.contain,
                    semanticLabel: image.isMuscleMap
                        ? context.t(
                            'Muscle diagram for ${exercise.nameFor(context.appLanguage)}',
                            'Muskelgrafik für ${exercise.nameFor(context.appLanguage)}',
                          )
                        : context.t(
                            'Image ${index + 1} for ${exercise.nameFor(context.appLanguage)}',
                            'Bild ${index + 1} für ${exercise.nameFor(context.appLanguage)}',
                          ),
                    errorBuilder: (_, _, _) => Text(
                      context.t(
                        'Could not open the exercise image.',
                        'Das Übungsbild konnte nicht geöffnet werden.',
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${image.author} · ${image.license}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 20),
              ],
              ..._exerciseDetails(context, exercise.details),
              if (images.isNotEmpty)
                ExpansionTile(
                  title: Text(context.t('Image credits', 'Bildquellen')),
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  children: [
                    for (final image in images)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: SelectableText(
                          '${image.author} – ${image.license}\n${image.source}\n${image.licenseUrl}',
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDevice(StudioDevice device) {
    final exercises = _deviceExercises(device).toList();
    final detail = _deviceSubtitle(device);
    final photoPath = device.photoPath;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: FractionallySizedBox(
          heightFactor: 0.8,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            children: [
              Text(
                device.name,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              if (detail != null) ...[const SizedBox(height: 8), Text(detail)],
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  _createDevice(existingDevice: device);
                },
                icon: const Icon(Icons.edit_outlined),
                label: Text(context.t('Edit device', 'Gerät bearbeiten')),
              ),
              if (photoPath != null) ...[
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    File(photoPath),
                    height: 240,
                    fit: BoxFit.contain,
                    semanticLabel: context.t(
                      'Photo of ${device.name}',
                      'Foto von ${device.name}',
                    ),
                    errorBuilder: (_, _, _) => Text(
                      context.t('Photo unavailable.', 'Foto nicht verfügbar.'),
                    ),
                  ),
                ),
              ],
              if (device.notes case final notes?) ...[
                const SizedBox(height: 16),
                Text(notes),
              ],
              if (exercises.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  context.t('Assigned exercises', 'Zugeordnete Übungen'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final exercise in exercises)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.fitness_center_rounded),
                    title: Text(exercise.nameFor(context.appLanguage)),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim();
    final ownMatches = _devices
        .where(
          (device) =>
              (_filters.isEmpty && device.matches(query)) ||
              _matchingDeviceExercises(device).isNotEmpty,
        )
        .toList();
    final customMatches = _customExercises.values.where((exercise) {
      final entry = exercise.asCatalogExercise();
      return _filters.matches(entry.details) && entry.matches(query);
    }).toList();
    final catalogMatches =
        _catalog?.search(query, filters: _filters) ?? const <CatalogExercise>[];
    final suggestions = query.isEmpty
        ? _replacementSuggestions(ownMatches, catalogMatches)
        : const <_ReplacementSuggestion>[];
    final suggestedDevices = {
      for (final item in suggestions)
        if (item.device != null) item.device!.id,
    };
    final suggestedExercises = {
      for (final item in suggestions)
        if (item.device == null) item.exercise.id,
    };
    final remainingDevices = ownMatches
        .where((device) => !suggestedDevices.contains(device.id))
        .toList();
    final remainingExercises = catalogMatches
        .where((exercise) => !suggestedExercises.contains(exercise.id))
        .toList();
    final ready = !_loading && !_loadFailed;
    final noMatches =
        ready &&
        catalogMatches.isEmpty &&
        ownMatches.isEmpty &&
        customMatches.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.replacementSource != null
              ? context.t(
                  'Choose a replacement exercise',
                  'Ersatzübung auswählen',
                )
              : widget.pickSource
              ? context.t(
                  'Choose an exercise or device',
                  'Übung oder Gerät auswählen',
                )
              : context.t('Devices & exercises', 'Geräte & Übungen'),
        ),
        actions: [
          if (!widget.pickSource)
            IconButton(
              tooltip: context.t(
                'Sources and licenses',
                'Quellen und Lizenzen',
              ),
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const ExerciseCatalogCreditsPage(),
                ),
              ),
            ),
          if (!widget.pickSource) const AppLanguageButton(),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => _updateSearch(),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: context.t(
                        'Search exercises or devices',
                        'Übungen oder Geräte suchen',
                      ),
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.t(
                                'Clear search',
                                'Suche löschen',
                              ),
                              onPressed: () {
                                _search.clear();
                                _updateSearch();
                              },
                              icon: const Icon(Icons.clear_rounded),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: CustomScrollView(
                    controller: _resultsScroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.list(
                          children: [
                            if (_loading) const LinearProgressIndicator(),
                            if (_loadFailed)
                              ListTile(
                                title: Text(
                                  context.t(
                                    'Could not load devices and exercises.',
                                    'Geräte und Übungen konnten nicht geladen werden.',
                                  ),
                                ),
                                trailing: TextButton(
                                  onPressed: () {
                                    setState(() {
                                      _loading = true;
                                      _loadFailed = false;
                                    });
                                    _initialize();
                                  },
                                  child: Text(
                                    context.t('Try again', 'Erneut versuchen'),
                                  ),
                                ),
                              ),
                            if (ready) ...[
                              _filterControls(),
                              const SizedBox(height: 8),
                              if (noMatches) ...[
                                Text(
                                  query.isEmpty
                                      ? context.t(
                                          'No exercises match these filters.',
                                          'Zu diesen Filtern gibt es keine passenden Übungen.',
                                        )
                                      : context.t(
                                          'No results for “$query”.',
                                          'Keine Ergebnisse für „$query“.',
                                        ),
                                ),
                                const SizedBox(height: 8),
                              ],
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => _createDevice(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: Text(
                                      context.t(
                                        'Add a custom device',
                                        'Eigenes Gerät hinzufügen',
                                      ),
                                    ),
                                  ),
                                  OutlinedButton.icon(
                                    onPressed: () => _saveCustomExercise(),
                                    icon: const Icon(Icons.add_rounded),
                                    label: Text(
                                      context.t(
                                        'Add a custom exercise',
                                        'Eigene Übung hinzufügen',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (suggestions.isNotEmpty) ...[
                              _sectionTitle(
                                context,
                                context.t(
                                  'Suggested replacements',
                                  'Passende Ersatzübungen',
                                ),
                              ),
                              for (final item in suggestions)
                                item.device == null
                                    ? _catalogEntry(item.exercise, ready)
                                    : _deviceEntry(
                                        item.device!,
                                        suggestedExercise: item.exercise,
                                      ),
                              const SizedBox(height: 12),
                            ],
                            if (remainingDevices.isNotEmpty)
                              _sectionTitle(
                                context,
                                context.t('My devices', 'Meine Geräte'),
                              ),
                          ],
                        ),
                      ),
                      if (remainingDevices.isNotEmpty)
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          sliver: SliverList.builder(
                            itemCount: remainingDevices.length,
                            itemBuilder: (_, index) =>
                                _deviceEntry(remainingDevices[index]),
                          ),
                        ),
                      if (customMatches.isNotEmpty) ...[
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverToBoxAdapter(
                            child: _sectionTitle(
                              context,
                              context.t('My exercises', 'Meine Übungen'),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          sliver: SliverList.builder(
                            itemCount: customMatches.length,
                            itemBuilder: (_, index) =>
                                _customExerciseEntry(customMatches[index]),
                          ),
                        ),
                      ],
                      if (remainingExercises.isNotEmpty) ...[
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverToBoxAdapter(
                            child: _sectionTitle(
                              context,
                              context.t(
                                'Exercise catalog · ${remainingExercises.length}',
                                'Übungskatalog · ${remainingExercises.length}',
                              ),
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: SliverList.builder(
                            itemCount: remainingExercises.length,
                            itemBuilder: (_, index) =>
                                _catalogEntry(remainingExercises[index], ready),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<_ReplacementSuggestion> _replacementSuggestions(
    List<StudioDevice> devices,
    List<CatalogExercise> exercises,
  ) {
    final catalog = _catalog;
    final source = widget.replacementSource;
    final original = _findExercise(source?.exerciseId);
    if (catalog == null || source == null || original == null) return const [];
    final candidates = <_ReplacementSuggestion>[];
    for (final device in devices) {
      if (device.id == source.deviceId) continue;
      _ReplacementSuggestion? candidate;
      for (final exercise in _matchingDeviceExercises(device)) {
        final score = catalog.replacementScore(original, exercise);
        if (score > 0 && score + 20 > (candidate?.score ?? 0)) {
          candidate = (exercise: exercise, device: device, score: score + 20);
        }
      }
      if (candidate != null) candidates.add(candidate);
    }
    for (final exercise in exercises) {
      if (exercise.id == original.id) continue;
      final score = catalog.replacementScore(original, exercise);
      if (score > 0) {
        candidates.add((exercise: exercise, device: null, score: score));
      }
    }
    candidates.sort((a, b) {
      final score = b.score.compareTo(a.score);
      return score == 0
          ? a.exercise.displayName.compareTo(b.exercise.displayName)
          : score;
    });
    return candidates.take(5).toList();
  }

  Widget _deviceEntry(
    StudioDevice device, {
    CatalogExercise? suggestedExercise,
  }) {
    final detail = _deviceSubtitle(device);
    final exerciseNames = switch (_deviceExercises(device).toList()) {
      [] => null,
      [final exercise] => exercise.nameFor(context.appLanguage),
      final entries => context.t(
        '${entries.length} exercises',
        '${entries.length} Übungen',
      ),
    };
    return _entry(
      title: device.name,
      subtitle: _joinDetails([
        if (suggestedExercise != null)
          context.t('Custom device', 'Eigenes Gerät'),
        suggestedExercise?.nameFor(context.appLanguage) ?? exerciseNames,
        detail,
      ]),
      photoPath: device.photoPath,
      onTap: widget.pickSource
          ? () => _selectDevice(device, suggestion: suggestedExercise)
          : () => _showDevice(device),
      trailing: widget.pickSource
          ? IconButton(
              tooltip: context.t(
                'View device details',
                'Gerätedetails ansehen',
              ),
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: () => _showDevice(device),
            )
          : null,
    );
  }

  Widget _customExerciseEntry(CustomExercise exercise) => _entry(
    title: exercise.name,
    subtitle: exercise.equipment,
    onTap: widget.pickSource
        ? () => _selectExercise(exercise.asCatalogExercise())
        : () => _saveCustomExercise(existingExercise: exercise),
    trailing: IconButton(
      tooltip: context.t('Edit exercise', 'Übung bearbeiten'),
      icon: const Icon(Icons.edit_outlined),
      onPressed: () => _saveCustomExercise(existingExercise: exercise),
    ),
  );

  Widget _catalogEntry(CatalogExercise exercise, bool ready) {
    final images = _catalog?.imagesFor(exercise) ?? const <CatalogImage>[];
    return _entry(
      title: exercise.nameFor(context.appLanguage),
      subtitle: exercise.equipmentFor(context.appLanguage),
      imageAsset: images.isEmpty ? null : images.first.asset,
      trailing: widget.pickSource
          ? IconButton(
              tooltip: context.t(
                'View exercise details',
                'Übungsdetails ansehen',
              ),
              icon: const Icon(Icons.info_outline_rounded),
              onPressed: () => _showExercise(exercise),
            )
          : null,
      onTap: widget.pickSource
          ? () => _selectExercise(exercise)
          : ready
          ? () => _showExercise(exercise)
          : null,
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }

  Widget _entry({
    required String title,
    String? subtitle,
    String? photoPath,
    String? imageAsset,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    const placeholder = Icon(Icons.fitness_center_rounded);
    final Widget? image;
    if (photoPath != null) {
      image = Image.file(
        File(photoPath),
        width: 44,
        height: 44,
        cacheWidth: 96,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    } else if (imageAsset != null) {
      image = Image.asset(
        imageAsset,
        width: 44,
        height: 44,
        cacheWidth: 120,
        fit: BoxFit.contain,
        excludeFromSemantics: true,
        errorBuilder: (_, _, _) => placeholder,
      );
    } else {
      image = null;
    }
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: image == null
            ? placeholder
            : ClipRRect(borderRadius: BorderRadius.circular(8), child: image),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        trailing:
            trailing ??
            Icon(
              widget.pickSource
                  ? Icons.add_rounded
                  : Icons.chevron_right_rounded,
            ),
        onTap: onTap,
      ),
    );
  }

  CatalogExercise? _findExercise(String? id) =>
      _customExercises[id]?.asCatalogExercise() ?? _catalog?.find(id);

  Iterable<CatalogExercise> _deviceExercises(StudioDevice device) sync* {
    for (final id in device.exerciseIds) {
      if (_findExercise(id) case final exercise?) yield exercise;
    }
  }

  Iterable<CatalogExercise> _matchingDeviceExercises(StudioDevice device) {
    final query = _search.text.trim();
    final deviceMatches = device.matches(query);
    return _deviceExercises(device).where(
      (exercise) =>
          _filters.matches(exercise.details) &&
          (deviceMatches || exercise.matches(query)),
    );
  }
}

typedef _ReplacementSuggestion = ({
  CatalogExercise exercise,
  StudioDevice? device,
  int score,
});

List<Widget> _exerciseDetails(
  BuildContext context,
  CatalogExerciseDetails details,
) {
  final facts = [
    if (details.primaryMuscles.isNotEmpty)
      (
        context.t('Primary muscles', 'Hauptmuskeln'),
        details.primaryMuscles
            .map((id) => exerciseMuscleLabel(id, language: context.appLanguage))
            .toSet()
            .join(', '),
      ),
    if (details.secondaryMuscles.isNotEmpty)
      (
        context.t('Secondary muscles', 'Nebenmuskeln'),
        details.secondaryMuscles
            .map((id) => exerciseMuscleLabel(id, language: context.appLanguage))
            .toSet()
            .join(', '),
      ),
    if (exerciseDifficultyLabel(
          details.difficulty,
          language: context.appLanguage,
        )
        case final difficulty?)
      (context.t('Difficulty', 'Schwierigkeit'), difficulty),
    if (details.setupEquipment.isNotEmpty)
      (
        context.t('Required accessories', 'Benötigtes Zubehör'),
        details.setupEquipment
            .map(
              (id) => exerciseEquipmentLabel(id, language: context.appLanguage),
            )
            .join(', '),
      ),
  ];
  return [
    for (final (label, value) in facts) ...[
      Text(label, style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 4),
      Text(value),
      const SizedBox(height: 12),
    ],
  ];
}

String? _deviceSubtitle(StudioDevice device) =>
    _joinDetails([device.manufacturer, device.model]);

String? _joinDetails(Iterable<String?> values) {
  final details = values.nonNulls;
  return details.isEmpty ? null : details.join(' · ');
}
