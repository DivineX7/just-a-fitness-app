import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'local_fitness_storage.dart';

enum AppLanguage {
  english('en'),
  german('de');

  const AppLanguage(this.code);

  final String code;

  String text(String english, String german) =>
      this == AppLanguage.german ? german : english;
}

extension AppLanguageContext on BuildContext {
  AppLanguage get appLanguage =>
      Localizations.maybeLocaleOf(this)?.languageCode == 'de'
      ? AppLanguage.german
      : AppLanguage.english;

  String t(String english, String german) => appLanguage.text(english, german);
}

class AppLanguageStore {
  AppLanguageStore({Future<Directory> Function()? directoryProvider})
    : _storage = LocalFitnessStorage(directoryProvider: directoryProvider);

  static const _fileName = 'app-language.txt';
  final LocalFitnessStorage _storage;

  Future<AppLanguage> load() => _storage.run((directory) async {
    final file = localDataFile(directory, _fileName);
    if (!await file.exists()) return AppLanguage.german;
    final code = (await file.readAsString()).trim();
    return code == AppLanguage.english.code
        ? AppLanguage.english
        : AppLanguage.german;
  });

  Future<void> save(AppLanguage language) => _storage.run(
    (directory) => writeLocalData(
      localDataFile(directory, _fileName),
      utf8.encode(language.code),
    ),
  );
}

class AppLanguageScope extends InheritedWidget {
  const AppLanguageScope({
    super.key,
    required this.onChanged,
    required super.child,
  });

  final ValueChanged<AppLanguage> onChanged;

  @override
  bool updateShouldNotify(AppLanguageScope oldWidget) =>
      onChanged != oldWidget.onChanged;
}

class AppLanguageButton extends StatelessWidget {
  const AppLanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AppLanguageScope>();
    if (scope == null) return const SizedBox.shrink();

    final language = context.appLanguage;
    final target = language == AppLanguage.german
        ? AppLanguage.english
        : AppLanguage.german;
    final label = target.text('🇬🇧 EN', '🇩🇪 DE');
    final tooltip = target.text('Switch to English', 'Auf Deutsch wechseln');
    return Tooltip(
      message: tooltip,
      excludeFromSemantics: true,
      child: TextButton(
        onPressed: () => scope.onChanged(target),
        child: Text(label, semanticsLabel: tooltip),
      ),
    );
  }
}
