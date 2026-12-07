import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException;
import 'package:material_ui/material_ui.dart';

import 'backup_codec.dart';
import 'backup_files.dart';
import 'backup_service.dart';
import 'training_plan_data.dart';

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

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on FormatException catch (error) {
      _announce(error.message);
    } on StateError catch (error) {
      _announce(error.message);
    } on PlatformException catch (error) {
      _announce(
        error.message ?? 'Die Aktion konnte nicht abgeschlossen werden.',
      );
    } catch (_) {
      _announce('Die Sicherung konnte nicht verarbeitet werden.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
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
      _announce('Lege unter „Pläne“ zuerst einen Trainingsplan an.');
      return null;
    }
    if (plans.length == 1) return plans.single;
    return showDialog<TrainingPlan>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Trainingsplan wählen'),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final plan in plans)
              ListTile(
                title: Text(plan.name),
                subtitle: Text(
                  _quantity(plan.days.length, 'Trainingstag', 'Trainingstage'),
                ),
                onTap: () => Navigator.pop(context, plan),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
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
        'Der Code ist zu groß für die Zwischenablage. Verwende die Sicherungsdatei.',
      );
      return;
    }
    final copy = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sicherungscode bereit'),
        content: Text(
          plan == null
              ? 'Plan und Verlauf. Gerätefotos kannst du als Sicherungsdatei mitnehmen.'
              : 'Trainingsplan „${plan.name}“ mit seinen verwendeten Geräten.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(context, true),
            icon: const Icon(Icons.content_copy_rounded),
            label: const Text('Code kopieren'),
          ),
        ],
      ),
    );
    if (!mounted || copy != true) return;
    await Clipboard.setData(ClipboardData(text: backup.code));
    _announce('Sicherungscode kopiert.');
  }

  Future<void> _exportFile() async {
    final backup = await widget.service.create(BackupKind.withPhotos);
    if (!mounted) return;
    final photos = _quantity(backup.photoCount, 'Gerätefoto', 'Gerätefotos');
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sicherungsdatei mit Fotos'),
        content: Text('Pläne und Verlauf · $photos'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Datei speichern'),
          ),
        ],
      ),
    );
    if (!mounted || save != true || !await widget.files.save(backup.code)) {
      return;
    }
    _announce('Sicherungsdatei gespeichert · $photos');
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
        title: const Text('Sicherung importieren'),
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
                'Trainingsplan',
                'Trainingspläne',
              ),
            ),
            Text(
              _quantity(
                payload.devices.length,
                'eigenes Gerät',
                'eigene Geräte',
              ),
            ),
            if (payload.customExercises.isNotEmpty)
              Text(
                _quantity(
                  payload.customExercises.length,
                  'eigene Übung',
                  'eigene Übungen',
                ),
              ),
            Text(
              _quantity(
                payload.workouts.history.length,
                'abgeschlossenes Training',
                'abgeschlossene Trainings',
              ),
            ),
            if (payload.workouts.active != null)
              const Text('1 laufendes Training'),
            Text(_quantity(payload.photos.length, 'Gerätefoto', 'Gerätefotos')),
            const SizedBox(height: 12),
            Text(
              payload.kind == BackupKind.plan
                  ? 'Der Plan wird als zusätzlicher Plan übernommen.'
                  : 'Die App ergänzt deine Daten und verwendet bei gleichen Kennungen die vorhandenen Einträge.',
            ),
            if (payload.plans.isNotEmpty ||
                payload.devices.isNotEmpty ||
                payload.customExercises.isNotEmpty ||
                payload.workouts.history.isNotEmpty ||
                payload.workouts.active != null)
              TextButton(
                onPressed: () => _showBackupContents(context, payload),
                child: const Text('Inhalt ansehen'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Importieren'),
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
          ? 'Sicherung importiert.'
          : 'Die Einträge aus dieser Sicherung sind bereits vorhanden.',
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
          detail: _quantity(plan.days.length, 'Trainingstag', 'Trainingstage'),
        ),
      for (final device in payload.devices)
        (
          name: device.name,
          detail: payload.photos.containsKey(device.id)
              ? 'Eigenes Gerät mit Foto'
              : 'Eigenes Gerät',
        ),
      for (final exercise in payload.customExercises)
        (name: exercise.name, detail: 'Eigene Übung'),
      for (final workout in workouts)
        (
          name: workout.name,
          detail:
              '${workout.completedAt == null ? 'Laufendes Training' : 'Training'} · ${_workoutDate(workout.startedAt)}',
        ),
    ];
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: const Text('Inhalt der Sicherung'),
            leading: IconButton(
              tooltip: 'Zurück zur Vorschau',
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
    appBar: AppBar(title: const Text('Sicherung')),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (_busy)
                const LinearProgressIndicator(
                  semanticsLabel: 'Sicherung wird bearbeitet',
                ),
              _section('Daten sichern', [
                _action(
                  Icons.event_note_rounded,
                  'Nur Plan',
                  'Code für einen Trainingsplan',
                  () => _exportCode(BackupKind.plan),
                ),
                _action(
                  Icons.history_rounded,
                  'Plan und Verlauf',
                  'Code für deine Trainingsdaten',
                  () => _exportCode(BackupKind.training),
                ),
                _action(
                  Icons.file_download_outlined,
                  'Sicherungsdatei mit Fotos',
                  'Datei lokal speichern',
                  _exportFile,
                ),
              ]),
              const SizedBox(height: 16),
              _section('Daten übernehmen', [
                _action(
                  Icons.content_paste_rounded,
                  'Code einfügen',
                  'Sicherungscode importieren',
                  _importCode,
                ),
                _action(
                  Icons.folder_open_rounded,
                  'Datei auswählen',
                  'Sicherungsdatei importieren',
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
        setState(() => _error = 'In der Zwischenablage steht kein Text.');
        return;
      }
      _code.text = text;
      setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Die Zwischenablage konnte nicht gelesen werden.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Sicherungscode einfügen'),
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
            labelText: 'Sicherungscode',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onChanged: (_) => setState(() => _error = null),
        ),
        TextButton.icon(
          onPressed: _paste,
          icon: const Icon(Icons.content_paste_rounded),
          label: const Text('Aus Zwischenablage'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(
        onPressed: _code.text.trim().isEmpty
            ? null
            : () => Navigator.pop(context, _code.text.trim()),
        child: const Text('Vorschau'),
      ),
    ],
  );
}

String _quantity(int count, String singular, String plural) =>
    '$count ${count == 1 ? singular : plural}';

String _workoutDate(DateTime value) {
  final date = value.toLocal();
  String pad(int number) => number.toString().padLeft(2, '0');
  return '${pad(date.day)}.${pad(date.month)}.${date.year} um ${pad(date.hour)}:${pad(date.minute)} Uhr';
}
