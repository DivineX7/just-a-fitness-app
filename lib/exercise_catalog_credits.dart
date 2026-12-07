import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

const _documents = [
  (
    title: 'OpenExerciseDB – Quelle und Änderungen',
    asset: 'assets/catalog/NOTICE.md',
  ),
  (
    title: 'OpenExerciseDB – Namensnennung',
    asset: 'assets/catalog/OPENEXERCISEDB-ATTRIBUTION.md',
  ),
  (
    title: 'Creative Commons BY-SA 4.0',
    asset: 'assets/catalog/LICENSE-CC-BY-SA-4.0.txt',
  ),
  (
    title: 'wger – Herkunft der Bilder',
    asset: 'assets/catalog/wger-image-credits.txt',
  ),
  (
    title: 'Open Exercise Art – Herkunft der Bilder',
    asset: 'assets/catalog/open-exercise-art-credits.txt',
  ),
];

class ExerciseCatalogCreditsPage extends StatelessWidget {
  const ExerciseCatalogCreditsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Quellen und Lizenzen')),
    body: FutureBuilder<AssetManifest>(
      future: AssetManifest.loadFromAssetBundle(rootBundle),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Quellen konnten nicht geladen werden.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final assets = snapshot.requireData.listAssets().toSet();
        return SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final document in _documents)
                    if (assets.contains(document.asset))
                      ListTile(
                        title: Text(document.title),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => _CreditDocumentPage(
                              title: document.title,
                              asset: document.asset,
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

class _CreditDocumentPage extends StatelessWidget {
  const _CreditDocumentPage({required this.title, required this.asset});

  final String title;
  final String asset;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      top: false,
      child: FutureBuilder<String>(
        future: rootBundle.loadString(asset),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('Dokument konnte nicht geladen werden.'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: SelectableText(snapshot.requireData),
              ),
            ),
          );
        },
      ),
    ),
  );
}
