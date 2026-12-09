import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'exercise_catalog_credits.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _externalLinks = MethodChannel(
    'de.fitnessapp.fitness_app/external_links',
  );

  Future<void> _openWebsite(BuildContext context) async {
    try {
      if (await _externalLinks.invokeMethod<bool>('openWebsite') == true) {
        return;
      }
    } on PlatformException {
      // The platform could not open the link.
    } on MissingPluginException {
      // The current platform does not implement the link handler.
    }
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.t(
            'Could not open the website.',
            'Die Website konnte nicht geöffnet werden.',
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    final paragraphs = [
      context.t(
        'Just Workout is an ad-free, offline workout tracker built around minimalist product design.',
        'Just Workout ist ein werbefreies Offline-Trainingstagebuch mit minimalistischem Produktdesign.',
      ),
      context.t(
        'Every feature should make it easier to plan a workout, log a set, review progress, or take your training data to a new device.',
        'Jede Funktion soll es einfacher machen, ein Training zu planen, einen Satz zu erfassen, den Fortschritt nachzuschlagen oder Trainingsdaten auf ein neues Gerät mitzunehmen.',
      ),
      context.t(
        'The app uses Material Design so that navigation, buttons, and feedback feel familiar. The goal is for anyone to open the app and log a set without instructions.',
        'Die App nutzt Material Design, damit Navigation, Schaltflächen und Rückmeldungen vertraut wirken. Jeder soll die App öffnen und ohne Anleitung einen Satz eintragen können.',
      ),
      context.t(
        'Privacy by design guides how the app handles your data. You can start without an account, and your training data stays on your device.',
        'Datenschutz ist von Anfang an Teil des Designs. Du kannst ohne Konto loslegen, und deine Trainingsdaten bleiben auf deinem Gerät.',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('About Just Workout', 'Über Just Workout')),
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: AspectRatio(
                      aspectRatio: 2,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          'assets/branding/just_workout_logo.png',
                          fit: BoxFit.contain,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                for (final paragraph in paragraphs) ...[
                  Text(paragraph, style: style),
                  const SizedBox(height: 12),
                ],
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.public_outlined),
                  title: const Text('Divine Labs'),
                  subtitle: const Text('divine-labs.link'),
                  trailing: const Icon(Icons.open_in_new_rounded),
                  onTap: () => _openWebsite(context),
                ),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(
                    context.t('Sources and licenses', 'Quellen und Lizenzen'),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => const ExerciseCatalogCreditsPage(),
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
