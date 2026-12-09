import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException;
import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'backup_codec.dart';
import 'backup_files.dart';
import 'backup_service.dart';
import 'training_plan_data.dart';
import 'workout_measurements.dart' show formatWorkoutDateTime;

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.service,
    required this.onImported,
    this.files = const BackupFiles(),
  });

  final BackupService service;
  final BackupFiles files;
  final VoidCallback onImported;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;

  String _t(String english, String german) =>
      mounted ? context.t(english, german) : english;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on FormatException catch (error) {
      _announceError(error.message);
    } on StateError catch (error) {
      _announceError(error.message);
    } on PlatformException catch (error) {
      _announceError(error.message ?? 'The action could not be completed.');
    } catch (_) {
      _announce(
        _t(
          'The backup could not be processed.',
          'Die Sicherung konnte nicht verarbeitet werden.',
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _announceError(String message) {
    _announce(
      _t(
        message,
        _germanBackupErrors[message] ??
            'Die Sicherung konnte nicht verarbeitet werden.',
      ),
    );
  }

  void _announce(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<TrainingPlan?> _choosePlan() async {
    final plans = await widget.service.listPlans();
    if (!mounted) return null;
    if (plans.isEmpty) {
      _announce(
        _t(
          'Create a workout plan in Plans first.',
          'Lege unter „Pläne“ zuerst einen Trainingsplan an.',
        ),
      );
      return null;
    }
    if (plans.length == 1) return plans.single;
    return showDialog<TrainingPlan>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('Choose a workout plan', 'Trainingsplan wählen')),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final plan in plans)
              ListTile(
                title: Text(plan.name),
                subtitle: Text(
                  _quantity(
                    plan.days.length,
                    _t('session', 'Einheit'),
                    _t('sessions', 'Einheiten'),
                  ),
                ),
                onTap: () => Navigator.pop(context, plan),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_t('Cancel', 'Abbrechen')),
          ),
        ],
      ),
    );
  }

  Future<void> _exportCode(BackupKind kind) async {
    final plan = kind == BackupKind.plan ? await _choosePlan() : null;
    if (!mounted || (kind == BackupKind.plan && plan == null)) return;
    final backup = await widget.service.create(kind, planId: plan?.id);
    if (!mounted) return;

    // The Android clipboard transmits text through a size-limited IPC buffer.
    if (defaultTargetPlatform == TargetPlatform.android &&
        backup.code.length > 400000) {
      _announce(
        _t(
          'The code is too large to copy. Save a backup file instead.',
          'Der Code ist zu groß für die Zwischenablage. Verwende die Sicherungsdatei.',
        ),
      );
      return;
    }
    final copy = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('Backup code ready', 'Sicherungscode bereit')),
        content: Text(
          plan == null
              ? _t(
                  'Includes plans and history. Use a backup file to include equipment photos.',
                  'Enthält Pläne und Verlauf. Verwende eine Sicherungsdatei, um Gerätefotos mitzunehmen.',
                )
              : _t(
                  'Includes “${plan.name}” and its equipment.',
                  'Enthält „${plan.name}“ und die verwendeten Geräte.',
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_t('Cancel', 'Abbrechen')),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.content_copy_rounded),
            label: Text(_t('Copy code', 'Code kopieren')),
          ),
        ],
      ),
    );
    if (!mounted || copy != true) return;
    await Clipboard.setData(ClipboardData(text: backup.code));
    _announce(_t('Backup code copied.', 'Sicherungscode kopiert.'));
  }

  Future<void> _exportFile() async {
    final backup = await widget.service.create(BackupKind.withPhotos);
    if (!mounted) return;
    final photos = _quantity(
      backup.photoCount,
      _t('equipment photo', 'Gerätefoto'),
      _t('equipment photos', 'Gerätefotos'),
    );
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('Backup file with photos', 'Sicherungsdatei mit Fotos')),
        content: Text(
          _t('Plans and history · $photos', 'Pläne und Verlauf · $photos'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_t('Cancel', 'Abbrechen')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_t('Save file', 'Datei speichern')),
          ),
        ],
      ),
    );
    if (!mounted || save != true || !await widget.files.save(backup.code)) {
      return;
    }
    _announce(
      _t(
        'Backup file saved · $photos',
        'Sicherungsdatei gespeichert · $photos',
      ),
    );
  }

  Future<void> _importCode() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _PasteCodeDialog(),
    );
    if (mounted && code != null) await _previewImport(code);
  }

  Future<void> _importFile() async {
    final code = await widget.files.open();
    if (mounted && code != null) await _previewImport(code);
  }

  Future<void> _previewImport(String code) async {
    final payload = await widget.service.read(code);
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_t('Import backup', 'Sicherung importieren')),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (payload.kind == BackupKind.plan)
              Text(
                payload.plans.single.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            Text(
              _quantity(
                payload.plans.length,
                _t('workout plan', 'Trainingsplan'),
                _t('workout plans', 'Trainingspläne'),
              ),
            ),
            Text(
              _quantity(
                payload.devices.length,
                _t('custom device', 'eigenes Gerät'),
                _t('custom devices', 'eigene Geräte'),
              ),
            ),
            if (payload.customExercises.isNotEmpty)
              Text(
                _quantity(
                  payload.customExercises.length,
                  _t('custom exercise', 'eigene Übung'),
                  _t('custom exercises', 'eigene Übungen'),
                ),
              ),
            Text(
              _quantity(
                payload.workouts.history.length,
                _t('completed workout', 'abgeschlossenes Training'),
                _t('completed workouts', 'abgeschlossene Trainings'),
              ),
            ),
            if (payload.workouts.active != null)
              Text(_t('1 active workout', '1 laufendes Training')),
            Text(
              _quantity(
                payload.photos.length,
                _t('equipment photo', 'Gerätefoto'),
                _t('equipment photos', 'Gerätefotos'),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              payload.kind == BackupKind.plan
                  ? _t(
                      'The plan will be added to your plans.',
                      'Der Plan wird als zusätzlicher Plan übernommen.',
                    )
                  : _t(
                      'The app adds missing entries and keeps existing entries with the same ID.',
                      'Die App ergänzt deine Daten und verwendet bei gleichen Kennungen die vorhandenen Einträge.',
                    ),
            ),
            if (payload.plans.isNotEmpty ||
                payload.devices.isNotEmpty ||
                payload.customExercises.isNotEmpty ||
                payload.workouts.history.isNotEmpty ||
                payload.workouts.active != null)
              TextButton(
                onPressed: () => _showBackupContents(context, payload),
                child: Text(_t('View contents', 'Inhalt ansehen')),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_t('Cancel', 'Abbrechen')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(_t('Import', 'Importieren')),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final result = await widget.service.restore(payload);
    if (!mounted) return;
    if (result.changed) widget.onImported();
    _announce(
      result.changed
          ? _t('Backup imported.', 'Sicherung importiert.')
          : _t(
              'These backup entries are already present.',
              'Die Einträge aus dieser Sicherung sind bereits vorhanden.',
            ),
    );
  }

  Future<void> _showBackupContents(
    BuildContext context,
    BackupPayload payload,
  ) {
    final workouts = [?payload.workouts.active, ...payload.workouts.history];
    final entries = <({String name, String detail})>[
      for (final plan in payload.plans)
        (
          name: plan.name,
          detail: _quantity(
            plan.days.length,
            _t('session', 'Einheit'),
            _t('sessions', 'Einheiten'),
          ),
        ),
      for (final device in payload.devices)
        (
          name: device.name,
          detail: payload.photos.containsKey(device.id)
              ? _t('Custom device with photo', 'Eigenes Gerät mit Foto')
              : _t('Custom device', 'Eigenes Gerät'),
        ),
      for (final exercise in payload.customExercises)
        (name: exercise.name, detail: _t('Custom exercise', 'Eigene Übung')),
      for (final workout in workouts)
        (
          name: workout.nameFor(context.appLanguage),
          detail:
              '${workout.completedAt == null ? _t('Active workout', 'Laufendes Training') : _t('Workout', 'Training')} · ${formatWorkoutDateTime(workout.startedAt, language: context.appLanguage)}',
        ),
    ];
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text(_t('Backup contents', 'Inhalt der Sicherung')),
            leading: IconButton(
              tooltip: _t('Back to preview', 'Zurück zur Vorschau'),
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 680),
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: entries.length,
                  itemBuilder: (_, index) {
                    final entry = entries[index];
                    return ListTile(
                      title: Text(entry.name),
                      subtitle: Text(entry.detail),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(_t('Backup', 'Sicherung')),
      actions: const [AppLanguageButton()],
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_busy)
                LinearProgressIndicator(
                  semanticsLabel: _t(
                    'Processing backup',
                    'Sicherung wird bearbeitet',
                  ),
                ),
              _section(_t('Back up data', 'Daten sichern'), [
                _action(
                  Icons.event_note_rounded,
                  _t('Plan only', 'Nur Plan'),
                  _t(
                    'Code for one workout plan',
                    'Code für einen Trainingsplan',
                  ),
                  () => _exportCode(BackupKind.plan),
                ),
                _action(
                  Icons.history_rounded,
                  _t('Plans and history', 'Pläne und Verlauf'),
                  _t(
                    'Code for your workout data',
                    'Code für deine Trainingsdaten',
                  ),
                  () => _exportCode(BackupKind.training),
                ),
                _action(
                  Icons.file_download_outlined,
                  _t('Backup file with photos', 'Sicherungsdatei mit Fotos'),
                  _t('Save a file to this device', 'Datei lokal speichern'),
                  _exportFile,
                ),
              ]),
              const SizedBox(height: 16),
              _section(_t('Restore data', 'Daten übernehmen'), [
                _action(
                  Icons.content_paste_rounded,
                  _t('Paste code', 'Code einfügen'),
                  _t('Import a backup code', 'Sicherungscode importieren'),
                  _importCode,
                ),
                _action(
                  Icons.folder_open_rounded,
                  _t('Choose file', 'Datei auswählen'),
                  _t('Import a backup file', 'Sicherungsdatei importieren'),
                  _importFile,
                ),
              ]),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _section(String title, List<Widget> actions) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
      Card.filled(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: Column(children: actions),
      ),
    ],
  );

  Widget _action(
    IconData icon,
    String title,
    String subtitle,
    Future<void> Function() onTap,
  ) => ListTile(
    enabled: !_busy,
    leading: Icon(icon),
    trailing: const Icon(Icons.chevron_right_rounded),
    title: Text(title),
    subtitle: Text(subtitle),
    onTap: _busy ? null : () => _run(onTap),
  );
}

class _PasteCodeDialog extends StatefulWidget {
  const _PasteCodeDialog();

  @override
  State<_PasteCodeDialog> createState() => _PasteCodeDialogState();
}

class _PasteCodeDialogState extends State<_PasteCodeDialog> {
  final _code = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text?.trim();
      if (text == null || text.isEmpty) {
        setState(
          () => _error = context.t(
            'There is no text on the clipboard.',
            'In der Zwischenablage steht kein Text.',
          ),
        );
        return;
      }
      _code.text = text;
      setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = context.t(
            'The clipboard could not be read.',
            'Die Zwischenablage konnte nicht gelesen werden.',
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.t('Paste backup code', 'Sicherungscode einfügen')),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          minLines: 3,
          maxLines: 5,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          decoration: InputDecoration(
            labelText: context.t('Backup code', 'Sicherungscode'),
            errorText: _error,
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        TextButton.icon(
          onPressed: _paste,
          icon: const Icon(Icons.content_paste_rounded),
          label: Text(context.t('From clipboard', 'Aus Zwischenablage')),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.t('Cancel', 'Abbrechen')),
      ),
      FilledButton(
        onPressed: _code.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _code.text.trim()),
        child: Text(context.t('Preview', 'Vorschau')),
      ),
    ],
  );
}

String _quantity(int count, String singular, String plural) =>
    '$count ${count == 1 ? singular : plural}';

const _germanBackupErrors = {
  'The action could not be completed.':
      'Die Aktion konnte nicht abgeschlossen werden.',
  'The backup format is not recognized.':
      'Das Format der Sicherung ist unbekannt.',
  'Checksum mismatch. The backup is damaged.':
      'Die Prüfsumme stimmt nicht. Die Sicherung ist beschädigt.',
  'Required equipment is missing from the backup.':
      'Ein benötigtes Gerät fehlt in der Sicherung.',
  'A required custom exercise is missing from the backup.':
      'Eine benötigte eigene Übung fehlt in der Sicherung.',
  'The backup contains invalid data.': 'Die Sicherung enthält ungültige Daten.',
  'An equipment photo in the backup is invalid.':
      'Ein Gerätefoto in der Sicherung ist ungültig.',
  'The backup is too large.': 'Die Sicherung ist zu groß.',
  'The workout plan was not found.': 'Der Trainingsplan wurde nicht gefunden.',
  'The equipment photos are too large for a single backup file.':
      'Die Gerätefotos sind für eine einzelne Sicherungsdatei zu groß.',
  'This backup contains an active workout. Finish the active workout on this device first.': 'Diese Sicherung enthält ein laufendes Training. Schließe zuerst das laufende Training auf diesem Gerät ab.',
  'The backup file exceeds the 96 MB limit.':
      'Die Sicherungsdatei ist größer als 96 MB.',
  'The backup file is not valid UTF-8.':
      'Die Sicherungsdatei ist kein gültiger UTF-8-Text.',
  'The backup file could not be saved.':
      'Die Sicherungsdatei konnte nicht gespeichert werden.',
  'The backup file could not be read.':
      'Die Sicherungsdatei konnte nicht gelesen werden.',
};
