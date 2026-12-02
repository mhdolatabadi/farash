import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:menval/app/app_theme.dart';
import 'package:menval/core/calendar/time_zone.dart';
import 'package:menval/core/settings/start_view.dart';
import 'package:menval/features/home/home_screen.dart';
import 'package:menval/features/projects/application/projects_controller.dart';
import 'package:menval/features/projects/data/project.dart';
import 'package:menval/features/tasks/application/quick_capture.dart';
import 'package:menval/features/tasks/data/task.dart';
import 'package:menval/features/tasks/presentation/inline_task_composer.dart';
import 'package:menval/features/tasks/presentation/project_tasks_view.dart';
import 'package:menval/features/time_tracking/time_tracking.dart';

import 'support/fake_projects_api.dart';
import 'support/fake_tasks_api.dart';

class _RecurrenceApi extends FakeTasksApi implements TimeApi {
  bool failRule = true;
  Completer<void>? waitForRule;
  @override
  Future<Map<String, dynamic>> timeRequest(
    String token,
    String method,
    String path, {
    Map<String, Object?>? body,
  }) async {
    await waitForRule?.future;
    if (failRule) throw StateError('transport unavailable');
    return {
      'recurrence': {'schedule': body!['schedule'], 'emitted': 0},
    };
  }
}

void main() {
  setUpAll(() async {
    for (final (name, path) in [
      ('Vazirmatn', 'assets/fonts/Vazirmatn-Regular.ttf'),
      ('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    ]) {
      await (FontLoader(name)..addFont(rootBundle.load(path))).load();
    }
  });
  setUp(() => debugTimeZoneOverride = 'Asia/Tehran');
  tearDown(() => debugTimeZoneOverride = null);

  for (final dark in [false, true]) {
    testWidgets(
      'inline capture keeps draft and clears last task with IME $dark',
      (tester) async {
        tester.view.physicalSize = const Size(320, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final api = FakeTasksApi();
        for (var i = 0; i < 24; i++) {
          api.seed('inbox', 'کار $i');
        }
        final projects = ProjectsController(
          api: FakeProjectsApi(),
          token: () => 'token',
        );
        addTearDown(projects.dispose);
        final key = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              locale: const Locale('fa'),
              supportedLocales: const [Locale('fa')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: dark ? MenvalTheme.dark() : MenvalTheme.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(1.3)),
                child: child!,
              ),
              home: HomeScreen(
                email: 'fixture@example.com',
                onLogout: () {},
                projects: projects,
                tasksApi: api,
                token: () => 'token',
                startView: StartView(value: StartView.inbox),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('menval-create-fab')));
        await tester.pumpAndSettle();
        final field = find.byKey(const ValueKey('inline-task-title'));
        await tester.enterText(field, 'پیش‌نویس فارسی English');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('بستن افزودن کار'));
        await tester.pumpAndSettle();
        expect(field, findsNothing);
        final hiddenField = find.byKey(
          const ValueKey('inline-task-title'),
          skipOffstage: false,
        );
        expect(
          tester.widget<TextField>(hiddenField).focusNode!.canRequestFocus,
          isFalse,
        );
        expect(tester.testTextInput.isVisible, isFalse);
        await tester.tap(find.byKey(const ValueKey('menval-create-fab')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(field).controller!.text,
          'پیش‌نویس فارسی English',
        );
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        final list = find
            .descendant(
              of: find.byType(ProjectTasksView),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('کار 23'),
          120,
          scrollable: list,
        );
        await tester.drag(list, const Offset(0, -400));
        await tester.pumpAndSettle();
        final composer = find.byType(InlineTaskComposer);
        expect(
          tester.getRect(find.text('کار 23')).bottom,
          lessThanOrEqualTo(tester.getRect(composer).top),
        );
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        expect(field, findsOneWidget);
        expect(tester.takeException(), isNull);
        if (Platform.environment['CAPTURE_GLASS_UI'] == '1') {
          await tester.runAsync(() async {
            final picture =
                await (key.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 1);
            final data = await picture.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '.impeccable/review/inline-task-${dark ? 'dark' : 'light'}-320-ime.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(data!.buffer.asUint8List());
            picture.dispose();
          });
        }
        api.failNext = StateError('offline');
        await tester.tap(find.byKey(const ValueKey('inline-task-submit')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextField>(field).controller!.text,
          'پیش‌نویس فارسی English',
        );
        expect(api.all, hasLength(24));
        expect(find.textContaining('offline'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('inline-task-submit')));
        await tester.pumpAndSettle();
        expect(api.all, hasLength(25));
        expect(api.all.last.projectId, 'inbox');
        expect(tester.widget<TextField>(field).controller!.text, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'inline recurrence retry cannot duplicate or change the saved task',
    (tester) async {
      final api = _RecurrenceApi();
      const inbox = Project(
        id: 'inbox',
        name: '',
        color: '#98503D',
        isInbox: true,
      );
      final session = QuickCaptureSession(
        api: api,
        token: () => 'token',
        projects: () => [inbox],
        defaultProject: () => inbox,
      );
      final confirmed = <Task>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InlineTaskComposer(
              session: session,
              projectName: 'صندوق ورودی',
              onCreated: confirmed.add,
              onClose: () {},
            ),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('inline-task-title')),
        'مطالعه هر روز',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('inline-task-submit')));
      await tester.pumpAndSettle();
      expect(api.all, hasLength(1));
      expect(confirmed, isEmpty);
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('inline-task-title')))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'تاریخ و ساعت'))
            .onPressed,
        isNull,
      );
      api.failRule = false;
      api.waitForRule = Completer<void>();
      await tester.tap(find.byKey(const ValueKey('inline-task-submit')));
      await tester.pump();
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const ValueKey('inline-task-submit')),
            )
            .onPressed,
        isNull,
      );
      api.waitForRule!.complete();
      await tester.pumpAndSettle();
      expect(api.all, hasLength(1));
      expect(confirmed, hasLength(1));
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('inline-task-title')))
            .controller!
            .text,
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
