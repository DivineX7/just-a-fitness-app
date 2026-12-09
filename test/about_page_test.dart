import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/exercise_catalog.dart';
import 'package:fitness_app/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _externalLinks = MethodChannel(
  'de.fitnessapp.fitness_app/external_links',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(ExerciseCatalog.load);

  for (final (locale, title, introduction, privacy, websiteError, licenses) in [
    (
      const Locale('en'),
      'About Just Workout',
      'Just Workout is an ad-free, offline workout tracker built around minimalist product design.',
      'Privacy by design',
      'Could not open the website.',
      'Sources and licenses',
    ),
    (
      const Locale('de'),
      'Über Just Workout',
      'Just Workout ist ein werbefreies Offline-Trainingstagebuch mit minimalistischem Produktdesign.',
      'Datenschutz ist von Anfang an Teil des Designs.',
      'Die Website konnte nicht geöffnet werden.',
      'Quellen und Lizenzen',
    ),
  ]) {
    testWidgets(
      'opens the About page from the ${locale.languageCode} catalog',
      (tester) async {
        tester.view.physicalSize = const Size(600, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final calls = <MethodCall>[];
        var websiteOpens = true;
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(_externalLinks, (call) async {
          calls.add(call);
          return websiteOpens;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(_externalLinks, null);
        });

        await tester.pumpWidget(
          MaterialApp(
            locale: locale,
            supportedLocales: const [Locale('en'), Locale('de')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: CatalogPage(store: _EmptyDeviceStore()),
          ),
        );
        await tester.pump();

        final infoButton = find.widgetWithIcon(
          IconButton,
          Icons.info_outline_rounded,
        );
        expect(tester.widget<IconButton>(infoButton).tooltip, title);
        await tester.tap(infoButton);
        await tester.pumpAndSettle();

        expect(find.widgetWithText(AppBar, title), findsOneWidget);
        expect(find.byType(Image).hitTestable(), findsOneWidget);
        expect(find.textContaining(introduction), findsOneWidget);
        expect(find.textContaining('Material Design'), findsOneWidget);
        final privacyParagraph = find.textContaining(privacy);
        await tester.scrollUntilVisible(privacyParagraph, 150);
        expect(privacyParagraph.hitTestable(), findsOneWidget);
        expect(find.textContaining('GitHub'), findsNothing);
        expect(calls, isEmpty);

        final website = find.widgetWithText(ListTile, 'Divine Labs');
        await tester.scrollUntilVisible(website, 150);
        expect(find.text('divine-labs.link'), findsOneWidget);
        expect(find.textContaining('GitHub'), findsNothing);
        await tester.tap(website);
        await tester.pump();
        expect(calls.single.method, 'openWebsite');
        expect(calls.single.arguments, isNull);

        websiteOpens = false;
        await tester.tap(website);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(calls, hasLength(2));
        expect(find.widgetWithText(SnackBar, websiteError), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 350));

        final credits = find.widgetWithText(ListTile, licenses);
        await tester.scrollUntilVisible(credits, 150);
        await tester.tap(credits);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.widgetWithText(AppBar, licenses), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      variant: const TargetPlatformVariant({TargetPlatform.windows}),
    );
  }
}

class _EmptyDeviceStore extends DeviceStore {
  @override
  Future<List<StudioDevice>> load() async => const [];

  @override
  Future<List<CustomExercise>> loadCustomExercises() async => const [];
}
