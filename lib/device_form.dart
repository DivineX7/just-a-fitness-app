import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'device_data.dart';
import 'device_photo.dart';
import 'exercise_catalog.dart';

class DeviceForm extends StatefulWidget {
  const DeviceForm({
    super.key,
    required this.store,
    required this.photoPicker,
    this.initialName = '',
    this.exerciseId,
    this.initialPhoto,
    this.catalog,
    this.existingDevice,
  });

  final DeviceStore store;
  final DevicePhotoPicker photoPicker;
  final String initialName;
  final String? exerciseId;
  final Uint8List? initialPhoto;
  final ExerciseCatalog? catalog;
  final StudioDevice? existingDevice;

  @override
  State<DeviceForm> createState() => _DeviceFormState();
}

class _DeviceFormState extends State<DeviceForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(
    text: widget.existingDevice?.name ?? widget.initialName,
  );
  final _nameFocus = FocusNode();
  late final _manufacturer = TextEditingController(
    text: widget.existingDevice?.manufacturer,
  );
  late final _model = TextEditingController(text: widget.existingDevice?.model);
  late final _notes = TextEditingController(text: widget.existingDevice?.notes);
  late Set<String> _exerciseIds = {
    ...?widget.existingDevice?.exerciseIds,
    ?widget.exerciseId,
  };
  late final FileImage? _existingPhoto =
      switch (widget.existingDevice?.photoPath) {
        final path? => FileImage(File(path)),
        null => null,
      };
  List<CustomExercise> _customExercises = const [];
  late Uint8List? _photo = widget.initialPhoto;
  bool _removePhoto = false;
  bool _picking = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadCustomExercises();
  }

  Future<void> _loadCustomExercises() async {
    try {
      final exercises = await widget.store.loadCustomExercises();
      if (mounted) setState(() => _customExercises = exercises);
    } catch (_) {
      if (mounted) {
        _showMessage(
          context.t(
            'Could not load custom exercises.',
            'Eigene Übungen konnten nicht geladen werden.',
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _manufacturer.dispose();
    _model.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(Future<Uint8List?> Function() picker) async {
    if (_picking || _saving) return;
    FocusScope.of(context).unfocus();
    setState(() => _picking = true);
    try {
      final picked = await picker();
      if (mounted && picked != null) {
        setState(() {
          _photo = picked;
          _removePhoto = false;
        });
      }
    } on DevicePhotoException catch (error) {
      if (mounted) _showMessage(error.messageFor(context.appLanguage));
    } catch (_) {
      if (mounted) {
        _showMessage(
          context.t(
            'Could not open the photo. Try again or choose another image.',
            'Foto konnte nicht geöffnet werden. Versuche es erneut oder wähle ein anderes Bild.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    if (_saving || _picking) return;
    if (!(_form.currentState?.validate() ?? false)) {
      _nameFocus.requestFocus();
      if (_nameFocus.context case final fieldContext?) {
        await Scrollable.ensureVisible(fieldContext);
      }
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final existing = widget.existingDevice;
      final exerciseIds = _exerciseIds.toList();
      final device = existing == null
          ? await widget.store.add(
              name: _name.text,
              manufacturer: _manufacturer.text,
              model: _model.text,
              exerciseIds: exerciseIds,
              notes: _notes.text,
              photoBytes: _photo,
            )
          : await widget.store.update(
              id: existing.id,
              name: _name.text,
              manufacturer: _manufacturer.text,
              model: _model.text,
              exerciseIds: exerciseIds,
              notes: _notes.text,
              photoBytes: _photo,
              removePhoto: _removePhoto,
            );
      if (_removePhoto || _photo != null) await _existingPhoto?.evict();
      if (mounted) Navigator.of(context).pop(device);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        _showMessage(
          context.t(
            'Could not save the device. Try again.',
            'Gerät konnte nicht gespeichert werden. Versuche es erneut.',
          ),
        );
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _photoSection(bool canEdit) {
    final style = OutlinedButton.styleFrom(minimumSize: const Size(0, 48));
    final ImageProvider<Object>? preview = switch (_photo) {
      final bytes? => MemoryImage(bytes),
      null => _removePhoto ? null : _existingPhoto,
    };
    return Card.filled(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.t('Device photo (optional)', 'Gerätefoto (optional)'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (preview != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image(
                  image: preview,
                  height: 180,
                  fit: BoxFit.contain,
                  semanticLabel: context.t('Device photo', 'Gerätefoto'),
                  errorBuilder: (_, _, _) => Text(
                    context.t(
                      'Could not load the device photo.',
                      'Das Gerätefoto konnte nicht geladen werden.',
                    ),
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: canEdit
                      ? () => setState(() {
                          _photo = null;
                          _removePhoto = _existingPhoto != null;
                        })
                      : null,
                  child: Text(context.t('Remove photo', 'Foto entfernen')),
                ),
              ),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  style: style,
                  onPressed: canEdit
                      ? () => _pickPhoto(
                          () => widget.photoPicker.takePhoto(
                            editingDeviceId: widget.existingDevice?.id,
                          ),
                        )
                      : null,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(context.t('Take photo', 'Foto aufnehmen')),
                ),
                OutlinedButton.icon(
                  style: style,
                  onPressed: canEdit
                      ? () => _pickPhoto(
                          () => widget.photoPicker.pickFromGallery(
                            editingDeviceId: widget.existingDevice?.id,
                          ),
                        )
                      : null,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(
                    context.t('Choose from gallery', 'Aus Galerie auswählen'),
                  ),
                ),
                OutlinedButton.icon(
                  style: style,
                  onPressed: canEdit
                      ? () => _pickPhoto(widget.photoPicker.pickFromFiles)
                      : null,
                  icon: const Icon(Icons.folder_open_outlined),
                  label: Text(
                    context.t('Choose from files', 'Aus Dateien auswählen'),
                  ),
                ),
              ],
            ),
            if (_picking) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                semanticsLabel: context.t('Loading photo', 'Foto wird geladen'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailsSection(bool canEdit) {
    return ExpansionTile(
      title: Text(
        context.t('More details (optional)', 'Weitere Angaben (optional)'),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
      children: [
        TextFormField(
          controller: _manufacturer,
          enabled: canEdit,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: context.t('Manufacturer', 'Hersteller'),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _model,
          enabled: canEdit,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(labelText: context.t('Model', 'Modell')),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _notes,
          enabled: canEdit,
          maxLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            labelText: context.t('Notes', 'Notizen'),
            hintText: context.t(
              'Seat setting 3, V-bar',
              'Sitzposition 3, V-Griff',
            ),
          ),
        ),
      ],
    );
  }

  Widget _exerciseSection(bool canEdit) => Card.outlined(
    margin: EdgeInsets.zero,
    child: ListTile(
      enabled: canEdit,
      title: Text(context.t('Assign exercises', 'Übungen zuordnen')),
      subtitle: Text(
        _exerciseIds.isEmpty
            ? 'Optional'
            : _exerciseIds.map(_exerciseName).join(', '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: canEdit ? _pickExercises : null,
    ),
  );

  String _exerciseName(String id) {
    for (final exercise in _customExercises) {
      if (exercise.id == id) return exercise.name;
    }
    final selected = widget.catalog?.find(id);
    if (selected != null) return selected.nameFor(context.appLanguage);
    for (final exercise in starterExercises) {
      if (exercise.id == id) return exercise.nameFor(context.appLanguage);
    }
    return context.t('Saved assignment', 'Gespeicherte Zuordnung');
  }

  Future<void> _pickExercises() async {
    FocusScope.of(context).unfocus();
    final ids = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _ExerciseAssignmentPage(
          catalog: widget.catalog,
          customExercises: _customExercises,
          selectedIds: _exerciseIds,
        ),
      ),
    );
    if (mounted && ids != null) setState(() => _exerciseIds = ids);
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = !_saving && !_picking;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.existingDevice == null
                ? context.t('New device', 'Neues Gerät')
                : context.t('Edit device', 'Gerät bearbeiten'),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Form(
                key: _form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _name,
                              focusNode: _nameFocus,
                              enabled: canEdit,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: InputDecoration(
                                labelText: context.t(
                                  'Device name',
                                  'Gerätename',
                                ),
                                hintText: context.t(
                                  'Left lat pulldown – Gym A',
                                  'Latzug links – Studio A',
                                ),
                              ),
                              validator: (value) =>
                                  value == null || value.trim().isEmpty
                                  ? context.t(
                                      'Enter a name for the device.',
                                      'Gib einen Namen für das Gerät ein.',
                                    )
                                  : null,
                            ),
                            const SizedBox(height: 16),
                            _exerciseSection(canEdit),
                            const SizedBox(height: 16),
                            _photoSection(canEdit),
                            const SizedBox(height: 8),
                            _detailsSection(canEdit),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: canEdit ? _save : null,
                        child: Text(
                          _saving
                              ? context.t('Saving…', 'Speichert…')
                              : context.t('Save device', 'Gerät speichern'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ExerciseAssignmentPage extends StatefulWidget {
  const _ExerciseAssignmentPage({
    required this.catalog,
    required this.customExercises,
    required this.selectedIds,
  });

  final ExerciseCatalog? catalog;
  final List<CustomExercise> customExercises;
  final Set<String> selectedIds;

  @override
  State<_ExerciseAssignmentPage> createState() =>
      _ExerciseAssignmentPageState();
}

class _ExerciseAssignmentPageState extends State<_ExerciseAssignmentPage> {
  final _search = TextEditingController();
  late final _selectedIds = {...widget.selectedIds};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text;
    final exercises = [
      for (final exercise in widget.customExercises)
        if (exercise.matches(query)) exercise.asCatalogExercise(),
      ...(widget.catalog?.search(query) ??
          starterExercises.where((exercise) => exercise.matches(query))),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Assign exercises', 'Übungen zuordnen')),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: context.t(
                        'Search exercises',
                        'Übungen suchen',
                      ),
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.t(
                                'Clear search',
                                'Suche leeren',
                              ),
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.clear_rounded),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    key: ValueKey(query),
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: exercises.isEmpty ? 1 : exercises.length,
                    itemBuilder: (context, index) {
                      if (exercises.isEmpty) {
                        return ListTile(
                          title: Text(
                            context.t(
                              'No exercises found',
                              'Keine Übungen gefunden',
                            ),
                          ),
                        );
                      }
                      final exercise = exercises[index];
                      final selected = _selectedIds.contains(exercise.id);
                      final language = context.appLanguage;
                      final equipment = exercise.equipmentFor(language);
                      return CheckboxListTile(
                        title: Text(exercise.nameFor(language)),
                        subtitle: equipment.isEmpty ? null : Text(equipment),
                        selected: selected,
                        value: selected,
                        onChanged: (value) => setState(() {
                          if (value == true) {
                            _selectedIds.add(exercise.id);
                          } else {
                            _selectedIds.remove(exercise.id);
                          }
                        }),
                      );
                    },
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: () => Navigator.pop(context, _selectedIds),
                      child: Text(
                        _selectedIds.isEmpty
                            ? context.t(
                                'Done without exercises',
                                'Ohne Übungen übernehmen',
                              )
                            : context.t(
                                'Done (${_selectedIds.length})',
                                'Übernehmen (${_selectedIds.length})',
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
