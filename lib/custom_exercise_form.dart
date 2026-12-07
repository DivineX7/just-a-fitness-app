import 'package:material_ui/material_ui.dart';

import 'device_data.dart';
import 'exercise_tracking.dart';

class CustomExerciseForm extends StatefulWidget {
  const CustomExerciseForm({
    super.key,
    required this.store,
    this.initialName = '',
    this.existingExercise,
  });

  final DeviceStore store;
  final String initialName;
  final CustomExercise? existingExercise;

  @override
  State<CustomExerciseForm> createState() => _CustomExerciseFormState();
}

class _CustomExerciseFormState extends State<CustomExerciseForm> {
  final _form = GlobalKey<FormState>();
  final _nameFocus = FocusNode();
  late final _name = TextEditingController(
    text: widget.existingExercise?.name ?? widget.initialName,
  );
  late final _equipment = TextEditingController(
    text: widget.existingExercise?.equipment,
  );
  late final _notes = TextEditingController(
    text: widget.existingExercise?.notes,
  );
  late ExerciseTracking _tracking =
      widget.existingExercise?.tracking ?? ExerciseTracking.weightReps;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _equipment.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_form.currentState?.validate() ?? false)) {
      _nameFocus.requestFocus();
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      final existing = widget.existingExercise;
      final exercise = existing == null
          ? await widget.store.addCustomExercise(
              name: _name.text,
              equipment: _equipment.text,
              notes: _notes.text,
              tracking: _tracking,
            )
          : await widget.store.updateCustomExercise(
              id: existing.id,
              name: _name.text,
              equipment: _equipment.text,
              notes: _notes.text,
              tracking: _tracking,
            );
      if (mounted) Navigator.of(context).pop(exercise);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Übung konnte nicht gespeichert werden. Versuche es erneut.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existingExercise == null ? 'Eigene Übung' : 'Übung bearbeiten',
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
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        TextFormField(
                          controller: _name,
                          focusNode: _nameFocus,
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(labelText: 'Name'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Gib der Übung einen Namen.'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<ExerciseTracking>(
                          initialValue: _tracking,
                          decoration: const InputDecoration(
                            labelText: 'Erfassung pro Satz',
                          ),
                          isExpanded: true,
                          items: [
                            for (final mode in ExerciseTracking.values)
                              DropdownMenuItem(
                                value: mode,
                                child: Text(
                                  _trackingLabel(mode),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) {
                                  if (value != null) _tracking = value;
                                },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _equipment,
                          enabled: !_saving,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Gerät oder Zubehör (optional)',
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _notes,
                          enabled: !_saving,
                          maxLines: 2,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: const InputDecoration(
                            labelText: 'Notiz (optional)',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Speichert …' : 'Übung speichern'),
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

String _trackingLabel(ExerciseTracking tracking) => switch (tracking) {
  ExerciseTracking.weightReps => 'Wiederholungen und Gewicht',
  ExerciseTracking.bodyweightReps => 'Wiederholungen mit Körpergewicht',
  ExerciseTracking.time => 'Dauer',
  ExerciseTracking.timeWeight => 'Dauer und Gewicht',
  ExerciseTracking.distanceTime => 'Dauer und Strecke',
};
