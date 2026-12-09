import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_language.dart';

const _documents =
    <({String title, String germanTitle, String asset, String? germanAsset})>[
      (
        title: 'OpenExerciseDB – source and changes',
        germanTitle: 'OpenExerciseDB – Quelle und Änderungen',
        asset: 'assets/catalog/NOTICE.md',
        germanAsset: 'assets/catalog/NOTICE.de.md',
      ),
      (
        title: 'OpenExerciseDB – attribution',
        germanTitle: 'OpenExerciseDB – Namensnennung',
        asset: 'assets/catalog/OPENEXERCISEDB-ATTRIBUTION.md',
        germanAsset: null,
      ),
      (
        title: 'Creative Commons BY-SA 4.0',
        germanTitle: 'Creative Commons BY-SA 4.0',
        asset: 'assets/catalog/LICENSE-CC-BY-SA-4.0.txt',
        germanAsset: null,
      ),
      (
        title: 'wger – image credits',
        germanTitle: 'wger – Herkunft der Bilder',
        asset: 'assets/catalog/wger-image-credits.txt',
        germanAsset: 'assets/catalog/wger-image-credits.de.txt',
      ),
      (
        title: 'Open Exercise Art – image credits',
        germanTitle: 'Open Exercise Art – Herkunft der Bilder',
        asset: 'assets/catalog/open-exercise-art-credits.txt',
        germanAsset: 'assets/catalog/open-exercise-art-credits.de.txt',
      ),
    ];

class ExerciseCatalogCreditsPage extends StatelessWidget {
  const ExerciseCatalogCreditsPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(context.t('Sources and licenses', 'Quellen und Lizenzen')),
    ),
    body: FutureBuilder<AssetManifest>(
      future: AssetManifest.loadFromAssetBundle(rootBundle),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              context.t(
                'Could not load the sources.',
                'Quellen konnten nicht geladen werden.',
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final assets = snapshot.requireData.listAssets().toSet();
        final language = context.appLanguage;
        final documents = [
          for (final document in _documents)
            (
              title: language.text(document.title, document.germanTitle),
              asset:
                  language == AppLanguage.german &&
                      assets.contains(document.germanAsset)
                  ? document.germanAsset!
                  : document.asset,
            ),
        ];
        return SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final document in documents)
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
            return Center(
              child: Text(
                context.t(
                  'Could not load the document.',
                  'Dokument konnte nicht geladen werden.',
                ),
              ),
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
