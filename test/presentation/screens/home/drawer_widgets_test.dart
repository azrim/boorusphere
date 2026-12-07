import 'dart:async';

import 'package:boorusphere/presentation/routes/app_page_route.dart';
import 'package:boorusphere/presentation/screens/home/drawer/drawer_navigation.dart';
import 'package:boorusphere/presentation/screens/home/drawer/widgets/drawer_section_header.dart';
import 'package:boorusphere/presentation/screens/home/drawer/widgets/drawer_tile.dart';
import 'package:boorusphere/presentation/theme/design_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {TextScaler textScaler = TextScaler.noScaling}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: textScaler),
      child: Scaffold(body: child),
    ),
  );
}

void main() {
  group('DrawerTile', () {
    testWidgets('renders label and subtitle and reports taps', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          DrawerTile(
            icon: Icons.settings_outlined,
            label: 'Settings',
            subtitle: 'Appearance',
            onTap: () => taps++,
          ),
        ),
      );

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Appearance'), findsOneWidget);

      await tester.tap(find.byType(DrawerTile));
      expect(taps, 1);
    });

    testWidgets('keeps the row at the minimum control height', (tester) async {
      await tester.pumpWidget(
        _host(const DrawerTile(icon: Icons.info_outline, label: 'About')),
      );

      final size = tester.getSize(find.byType(DrawerTile));
      expect(size.height, greaterThanOrEqualTo(DesignTokens.controlHeightMin));
    });

    testWidgets('wraps instead of truncating at a large text scale', (
      tester,
    ) async {
      await tester.pumpWidget(
        _host(
          const SizedBox(
            width: 160,
            child: DrawerTile(
              icon: Icons.cloud_download_outlined,
              label: 'Downloads and offline library',
            ),
          ),
          textScaler: const TextScaler.linear(1.6),
        ),
      );

      final label = tester.widget<Text>(
        find.text('Downloads and offline library'),
      );
      expect(label.maxLines, 2);
    });
  });

  group('DrawerSectionHeader', () {
    testWidgets('uppercases the label and shows the count', (tester) async {
      await tester.pumpWidget(
        _host(const DrawerSectionHeader('Servers', count: 3)),
      );

      expect(find.text('SERVERS'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('uses the locale mapping for dotted i', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Localizations.override(
              context: context,
              locale: const Locale('tr'),
              child: const Scaffold(body: DrawerSectionHeader('Library')),
            ),
          ),
        ),
      );

      expect(find.text('LİBRARY'), findsOneWidget);
    });
  });

  group('scheduleDrawerCloseOnCover', () {
    Widget drawerHost({
      required GlobalKey<ScaffoldState> scaffoldKey,
      required GlobalKey<NavigatorState> navKey,
    }) {
      return MaterialApp(
        navigatorKey: navKey,
        onGenerateRoute: (settings) {
          if (settings.name == '/second') {
            return AppPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('second')),
            );
          }
          return AppPageRoute<void>(
            settings: settings,
            motion: AppPageMotion.root,
            builder: (_) => Scaffold(
              key: scaffoldKey,
              drawer: Drawer(
                child: Builder(
                  builder: (drawerContext) => TextButton(
                    onPressed: () {
                      scheduleDrawerCloseOnCover(drawerContext);
                      unawaited(navKey.currentState!.pushNamed('/second'));
                    },
                    child: const Text('Open settings'),
                  ),
                ),
              ),
              body: const Text('home'),
            ),
          );
        },
      );
    }

    testWidgets(
      'keeps drawer open mid-transition, closes on cover, and lands closed on pop',
      (tester) async {
        final scaffoldKey = GlobalKey<ScaffoldState>();
        final navKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          drawerHost(scaffoldKey: scaffoldKey, navKey: navKey),
        );

        scaffoldKey.currentState!.openDrawer();
        await tester.pumpAndSettle();
        expect(scaffoldKey.currentState!.isDrawerOpen, isTrue);

        await tester.tap(find.text('Open settings'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 170));

        // Mid-push: home recedes with the drawer still open so it stays a
        // static surface while the pushed route slides in.
        expect(scaffoldKey.currentState!.isDrawerOpen, isTrue);
        expect(find.text('Open settings'), findsOneWidget);

        await tester.pumpAndSettle();
        expect(scaffoldKey.currentState!.isDrawerOpen, isFalse);

        // Wait well past drawer settle duration while offstage, then pop.
        await tester.pump(const Duration(milliseconds: 500));
        navKey.currentState!.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(scaffoldKey.currentState!.isDrawerOpen, isFalse);
        expect(find.text('Open settings'), findsNothing);

        await tester.pumpAndSettle();
        expect(scaffoldKey.currentState!.isDrawerOpen, isFalse);
        expect(find.text('Open settings'), findsNothing);
        expect(find.text('home'), findsOneWidget);
      },
    );

    testWidgets(
      'detaches listener cleanly when pushed route is popped mid-transition',
      (tester) async {
        final scaffoldKey = GlobalKey<ScaffoldState>();
        final navKey = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          drawerHost(scaffoldKey: scaffoldKey, navKey: navKey),
        );

        scaffoldKey.currentState!.openDrawer();
        await tester.pumpAndSettle();
        expect(scaffoldKey.currentState!.isDrawerOpen, isTrue);

        await tester.tap(find.text('Open settings'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        // Pop before the push completes: secondaryAnimation dismisses back to 0.
        navKey.currentState!.pop();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(scaffoldKey.currentState!.isDrawerOpen, isTrue);

        // A later completed push still closes only if freshly scheduled, not
        // from the detached listener.
        await tester.tap(find.text('Open settings'));
        await tester.pumpAndSettle();
        expect(scaffoldKey.currentState!.isDrawerOpen, isFalse);
      },
    );
  });
}
