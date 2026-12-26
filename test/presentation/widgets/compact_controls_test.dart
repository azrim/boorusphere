import 'package:boorusphere/data/repository/setting/user_setting_repo.dart';
import 'package:boorusphere/domain/provider.dart';
import 'package:boorusphere/presentation/i18n/strings.g.dart';
import 'package:boorusphere/presentation/provider/app_theme.dart';
import 'package:boorusphere/presentation/provider/booru/entity/page_data.dart';
import 'package:boorusphere/presentation/screens/home/home_content.dart';
import 'package:boorusphere/presentation/widgets/settings_sheet.dart';
import 'package:boorusphere/presentation/widgets/sheet_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class _LargeText extends TextScaler {
  const _LargeText();

  @override
  double get textScaleFactor => 2;

  @override
  double scale(double size) => size * (size >= 20 ? 1.45 : 2);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final loader = FontLoader('Geist');
    for (final weight in [400, 500, 600, 700]) {
      loader.addFont(rootBundle.load('assets/fonts/Geist-$weight.ttf'));
    }
    await loader.load();
    await LocaleSettings.setLocale(AppLocale.idId);
  });

  for (final scaler in [const TextScaler.linear(2), const _LargeText()]) {
    testWidgets('page controls reserve separate targets at $scaler', (
      tester,
    ) async {
      final canReturn = ValueNotifier(false);
      final scrolling = ValueNotifier(false);
      addTearDown(canReturn.dispose);
      addTearDown(scrolling.dispose);
      var nextTaps = 0;
      var topTaps = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsRepoProvider.overrideWithValue(UserSettingsRepo(null)),
          ],
          child: TranslationProvider(
            child: MaterialApp(
              theme: AppThemeData.from().day,
              home: Scaffold(
                body: MediaQuery(
                  data: MediaQueryData(textScaler: scaler),
                  child: SizedBox(
                    width: 360,
                    child: HomePageControls(
                      data: const PageData(
                        pageIndex: 123,
                        hasPrev: true,
                        hasNext: true,
                      ),
                      loading: false,
                      showPagination: true,
                      allowBackToTop: true,
                      canBackToTop: canReturn,
                      isScrolling: scrolling,
                      onPrev: () {},
                      onNext: () => nextTaps++,
                      onBackToTop: () => topTaps++,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Rect button(IconData icon) => tester.getRect(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
      );
      final before = button(Icons.chevron_right);
      canReturn.value = true;
      await tester.pumpAndSettle();
      final next = button(Icons.chevron_right);
      final top = button(Icons.arrow_upward_rounded);
      expect(next, before);
      expect(next.right, lessThan(top.left));
      expect(find.bySemanticsLabel('Halaman 123'), findsOneWidget);
      await tester.tapAt(next.centerRight - const Offset(2, 0));
      await tester.tapAt(top.centerLeft + const Offset(2, 0));
      expect(nextTaps, 1);
      expect(topTaps, 1);
    });

    testWidgets('narrow tabs keep accessible counts at $scaler', (
      tester,
    ) async {
      var index = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemeData.from().day,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: scaler),
              child: SizedBox(
                width: 360,
                child: SheetTabs(
                  tabs: const [
                    SheetTab('Rincian'),
                    SheetTab('Tag', count: '123'),
                    SheetTab('Tautan', count: '4'),
                  ],
                  index: 0,
                  onChanged: (value) => index = value,
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Tautan 4'), findsOneWidget);
      await tester.tap(find.text('Tautan'));
      expect(index, 2);
    });
  }

  testWidgets('landscape keyboard keeps input and save reachable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 360);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      TranslationProvider(
        child: MaterialApp(
          theme: AppThemeData.from().day,
          home: const Scaffold(body: Text('Home')),
        ),
      ),
    );
    final result = showTextSheet(
      context: tester.element(find.text('Home')),
      title: 'Chat ID',
      saveLabel: 'Save',
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, '123');
    for (final height in [120.0, 160.0, 180.0, 200.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: height);
      await tester.pumpAndSettle();
      expect(tester.getSize(field).height, greaterThanOrEqualTo(40));
      expect(tester.getBottomLeft(field).dy, lessThanOrEqualTo(360 - height));
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .focusNode
            .hasFocus,
        isTrue,
      );
    }
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(await result, '123');
  });
}
