import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'training_plan_data.dart';
import 'training_plan_editor.dart';

class TrainingPlansPage extends StatefulWidget {
  const TrainingPlansPage({
    super.key,
    required this.store,
    required this.selectExercise,
    required this.visible,
  });

  final TrainingPlanStore store;
  final Future<PlanExerciseSource?> Function(BuildContext) selectExercise;
  final bool visible;

  @override
  State<TrainingPlansPage> createState() => _TrainingPlansPageState();
}

class _TrainingPlansPageState extends State<TrainingPlansPage> {
  List<TrainingPlan> _plans = [];
  bool _loading = true;
  bool _loadFailed = false;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _loadPlans();
  }

  @override
  void didUpdateWidget(TrainingPlansPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) _loadPlans();
  }

  Future<void> _loadPlans() async {
    try {
      final plans = await widget.store.load();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _loading = false;
        _loadFailed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _editPlan([TrainingPlan? plan]) async {
    final saved = await TrainingPlanEditor.open(
      context,
      store: widget.store,
      selectExercise: widget.selectExercise,
      initialPlan: plan,
    );
    if (!mounted || saved == null) return;
    setState(() {
      final index = _plans.indexWhere((plan) => plan.id == saved.id);
      if (index < 0) {
        _plans = [..._plans, saved];
      } else {
        _plans = [..._plans]..[index] = saved;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Workout plans', 'Trainingspläne')),
        actions: const [AppLanguageButton()],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: _buildContent(),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    if (_loading) return const CircularProgressIndicator();
    if (_loadFailed) {
      return ListTile(
        title: Text(
          context.t(
            'Could not load workout plans.',
            'Trainingspläne konnten nicht geladen werden.',
          ),
        ),
        trailing: TextButton(
          onPressed: () {
            setState(() {
              _loading = true;
              _loadFailed = false;
            });
            _loadPlans();
          },
          child: Text(context.t('Try again', 'Erneut versuchen')),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _plans.length + 1,
      itemBuilder: (_, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: FilledButton.icon(
              onPressed: () => _editPlan(),
              icon: const Icon(Icons.add_rounded),
              label: Text(
                context.t('Create workout plan', 'Trainingsplan erstellen'),
              ),
            ),
          );
        }
        final plan = _plans[index - 1];
        final dayCount = plan.days.length;
        return Card(
          elevation: 0,
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(plan.name),
            subtitle: Text(
              dayCount == 1
                  ? context.t('1 session', '1 Einheit')
                  : context.t('$dayCount sessions', '$dayCount Einheiten'),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _editPlan(plan),
          ),
        );
      },
    );
  }
}
