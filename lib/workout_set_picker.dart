import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'training_plan_data.dart';
import 'workout_data.dart';
import 'workout_measurements.dart';

typedef _NumberedSet = ({int number, WorkoutSet set});
typedef _SetGroup = ({WorkoutSession session, List<_NumberedSet> sets});

Future<({String sessionId, String setId})?> showSavedWorkoutSetPicker(
  BuildContext context, {
  required WorkoutSession current,
  required WorkoutExercise exercise,
  required List<WorkoutSession> history,
}) {
  final currentSets = [
    for (final (index, set) in exercise.sets.indexed)
      if (set.completed) (number: index + 1, set: set),
  ];
  final groups = <_SetGroup>[
    if (currentSets.isNotEmpty) (session: current, sets: currentSets),
  ];
  for (final session in history) {
    if (session.id == current.id || session.completedAt == null) continue;
    final sets = completedSetsForSource(session, exercise.source);
    if (sets.isEmpty) continue;
    groups.add((
      session: session,
      sets: [
        for (final (index, set) in sets.indexed) (number: index + 1, set: set),
      ],
    ));
  }

  return showModalBottomSheet<({String sessionId, String setId})>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 680),
    builder: (context) => SafeArea(
      top: false,
      child: FractionallySizedBox(
        heightFactor: 0.8,
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          itemCount: groups.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        context.t(
                          'Choose a set to copy',
                          'Satz zum Kopieren wählen',
                        ),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                    if (groups.isEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        context.t(
                          'No saved sets for ${exercise.source.nameFor(context.appLanguage)} yet.',
                          'Für ${exercise.source.nameFor(context.appLanguage)} gibt es noch keine gespeicherten Sätze.',
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }
            return _setGroupCard(
              context,
              groups[index - 1],
              current.id,
              exercise.source,
            );
          },
        ),
      ),
    ),
  );
}

Widget _setGroupCard(
  BuildContext context,
  _SetGroup group,
  String currentId,
  PlanExerciseSource source,
) {
  final textTheme = Theme.of(context).textTheme;
  final language = context.appLanguage;
  final date = formatWorkoutDateTime(
    group.session.startedAt,
    language: language,
  );
  final name = group.session.nameFor(language);
  final isCurrent = group.session.id == currentId;
  return Card.filled(
    clipBehavior: Clip.antiAlias,
    margin: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  isCurrent
                      ? language.text('This workout', 'Dieses Training')
                      : name,
                  style: textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isCurrent ? '$name · $date' : date,
                style: textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const Divider(height: 1, indent: 16, endIndent: 16),
        for (final entry in group.sets)
          ListTile(
            title: Text(
              language.text('Set ${entry.number}', 'Satz ${entry.number}'),
            ),
            subtitle: Text(
              formatWorkoutSet(
                entry.set,
                loadMode: source.loadMode,
                weightFirst: source.tracking.usesReps,
                language: language,
              ),
            ),
            trailing: const Icon(Icons.content_copy_rounded),
            onTap: () => Navigator.pop(context, (
              sessionId: group.session.id,
              setId: entry.set.id,
            )),
          ),
      ],
    ),
  );
}
