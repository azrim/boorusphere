import 'package:boorusphere/presentation/routes/app_page_route.dart';
import 'package:boorusphere/presentation/routes/predictive_back_scope.dart';
import 'package:boorusphere/presentation/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GlobalKey<NavigatorState> nav;

  setUp(() => nav = GlobalKey<NavigatorState>());

  Future<void> openSecond(WidgetTester tester) async {
    nav.currentState!.pushNamed('/second');
    await tester.pumpAndSettle();
  }

  testWidgets('a page arrives from the direction of travel', (tester) async {
    await tester.pumpWidget(_app(nav));
    await tester.pumpAndSettle();

    nav.currentState!.pushNamed('/second');
    await _onstage(tester);
    final start = tester.getTopLeft(find.text('second'));

    await tester.pump(const Duration(milliseconds: 120));
    final middle = tester.getTopLeft(find.text('second'));

    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('second'));

    expect(start.dx - rest.dx, closeTo(AppMotion.pageTravel, 0.01));
    expect(middle.dx, lessThan(start.dx));
  });

  testWidgets('a forward route stays opaque mid-transition', (tester) async {
    await tester.pumpWidget(_app(nav));
    await tester.pumpAndSettle();

    nav.currentState!.pushNamed('/second');
    await _onstage(tester);
    await tester.pump(const Duration(milliseconds: 100));

    final fade = tester.widget<FadeTransition>(
      find.ancestor(
        of: find.text('second'),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, 1.0);
  });

  testWidgets('the covered page steps back in depth and stays opaque', (
    tester,
  ) async {
    await tester.pumpWidget(_app(nav));
    await tester.pumpAndSettle();
    final startCenter = tester.getCenter(find.text('root'));

    nav.currentState!.pushNamed('/second');
    await _onstage(tester);
    await tester.pump(const Duration(milliseconds: 170));
    final middleCenter = tester.getCenter(find.text('root'));
    // An opaque page leaves the tree once the one above it has landed, so the
    // last frame of the transition is the last chance to read it.
    await tester.pump(const Duration(milliseconds: 169));
    final coveredCenter = tester.getCenter(find.text('root'));

    expect(middleCenter.dx, lessThan(startCenter.dx));
    expect(coveredCenter.dx, lessThan(middleCenter.dx));
    expect(
      startCenter.dx - coveredCenter.dx,
      closeTo(AppMotion.pageRecede, 0.5),
    );
    final fade = tester.widget<FadeTransition>(
      find.ancestor(
        of: find.text('root'),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, 1.0);
  });

  testWidgets('reduced motion keeps the change of page, drops the travel', (
    tester,
  ) async {
    await tester.pumpWidget(_app(nav, reducedMotion: true));
    await tester.pumpAndSettle();
    final rootStart = tester.getTopLeft(find.text('root'));

    nav.currentState!.pushNamed('/second');
    await _onstage(tester);
    await tester.pump(const Duration(milliseconds: 60));

    final second = tester.getTopLeft(find.text('second'));
    final fade = tester.widget<FadeTransition>(
      find.ancestor(
        of: find.text('second'),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, lessThan(1.0));
    expect(tester.getTopLeft(find.text('root')), rootStart);

    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('second')), second);
  });

  testWidgets('a shared-subject route leaves the page below alone', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(nav, secondMotion: AppPageMotion.shared, secondOpaque: false),
    );
    await tester.pumpAndSettle();
    final rootStart = tester.getTopLeft(find.text('root'));

    await openSecond(tester);

    expect(tester.getTopLeft(find.text('root')), rootStart);
  });

  testWidgets('the back gesture drives the transition and committing pops', (
    tester,
  ) async {
    await tester.pumpWidget(_app(nav));
    await openSecond(tester);
    final rest = tester.getTopLeft(find.text('second'));

    await _backGesture(tester, 'startBackGesture', progress: 0);
    await tester.pump();
    await _backGesture(tester, 'updateBackGestureProgress', progress: 0.5);
    await tester.pump();

    final dragged = tester.getTopLeft(find.text('second'));
    expect(dragged.dx - rest.dx, closeTo(AppMotion.pageTravel / 2, 0.01));

    await _backGesture(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
  });

  testWidgets('a cancelled gesture returns the page to rest', (tester) async {
    await tester.pumpWidget(_app(nav));
    await openSecond(tester);
    final rest = tester.getTopLeft(find.text('second'));

    await _backGesture(tester, 'startBackGesture', progress: 0);
    await tester.pump();
    await _backGesture(tester, 'updateBackGestureProgress', progress: 0.4);
    await tester.pump();
    await _backGesture(tester, 'cancelBackGesture');
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('second')), rest);
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('the lock cover refuses the gesture and keeps the page', (
    tester,
  ) async {
    await tester.pumpWidget(_app(nav, backAllowed: false));
    await openSecond(tester);
    final rest = tester.getTopLeft(find.text('second'));

    await _backGesture(tester, 'startBackGesture', progress: 0);
    await tester.pump();
    await _backGesture(tester, 'updateBackGestureProgress', progress: 0.5);
    await tester.pump();
    expect(tester.getTopLeft(find.text('second')), rest);

    await _backGesture(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('a page that will not pop refuses the gesture', (tester) async {
    await tester.pumpWidget(_app(nav, secondCanPop: false));
    await openSecond(tester);
    final rest = tester.getTopLeft(find.text('second'));

    await _backGesture(tester, 'startBackGesture', progress: 0);
    await tester.pump();
    await _backGesture(tester, 'updateBackGestureProgress', progress: 0.5);
    await tester.pump();
    expect(tester.getTopLeft(find.text('second')), rest);

    await _backGesture(tester, 'commitBackGesture');
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('RTL flips forward arrival and covered recede directions', (
    tester,
  ) async {
    await tester.pumpWidget(_app(nav, textDirection: TextDirection.rtl));
    await tester.pumpAndSettle();
    final rootStartCenter = tester.getCenter(find.text('root'));

    nav.currentState!.pushNamed('/second');
    await _onstage(tester);
    final start = tester.getTopLeft(find.text('second'));

    await tester.pump(const Duration(milliseconds: 170));
    final rootMiddleCenter = tester.getCenter(find.text('root'));
    await tester.pump(const Duration(milliseconds: 169));
    final rootCoveredCenter = tester.getCenter(find.text('root'));
    expect(rootMiddleCenter.dx, greaterThan(rootStartCenter.dx));
    expect(rootCoveredCenter.dx, greaterThan(rootMiddleCenter.dx));

    await tester.pumpAndSettle();
    final rest = tester.getTopLeft(find.text('second'));
    expect(rest.dx - start.dx, closeTo(AppMotion.pageTravel, 0.01));
  });
}

Future<void> _onstage(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

Widget _app(
  GlobalKey<NavigatorState> nav, {
  bool reducedMotion = false,
  bool backAllowed = true,
  bool secondCanPop = true,
  bool secondOpaque = true,
  AppPageMotion secondMotion = AppPageMotion.forward,
  TextDirection textDirection = TextDirection.ltr,
}) {
  Route<dynamic> generate(RouteSettings settings) {
    final isRoot = settings.name == '/';
    return AppPageRoute<void>(
      motion: isRoot ? AppPageMotion.root : secondMotion,
      opaque: isRoot ? true : secondOpaque,
      builder: (context) {
        final page = Scaffold(
          body: Center(child: Text(isRoot ? 'root' : 'second')),
        );
        if (!isRoot && !secondCanPop) {
          return PopScope(canPop: false, child: page);
        }
        return page;
      },
    );
  }

  return MaterialApp.router(
    routerConfig: RouterConfig<Object>(
      routerDelegate: _StackDelegate(navigatorKey: nav, generate: generate),
      backButtonDispatcher: _SwallowingDispatcher(blocked: () => !backAllowed),
    ),
    builder: (context, child) => Directionality(
      textDirection: textDirection,
      child: BackGate(
        allowed: backAllowed,
        child: MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reducedMotion),
          child: child!,
        ),
      ),
    ),
  );
}

class _StackDelegate extends RouterDelegate<Object>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Object> {
  _StackDelegate({required this.navigatorKey, required this.generate});

  @override
  final GlobalKey<NavigatorState> navigatorKey;

  final Route<dynamic> Function(RouteSettings settings) generate;

  @override
  Widget build(BuildContext context) {
    return Navigator(
      key: navigatorKey,
      initialRoute: '/',
      onGenerateRoute: generate,
    );
  }

  @override
  Future<void> setNewRoutePath(Object configuration) async {}
}

class _SwallowingDispatcher extends RootBackButtonDispatcher {
  _SwallowingDispatcher({required this.blocked});

  final bool Function() blocked;

  @override
  Future<bool> didPopRoute() async {
    if (blocked()) return true;
    return super.didPopRoute();
  }
}

Future<void> _backGesture(
  WidgetTester tester,
  String method, {
  double progress = 0,
}) async {
  final arguments =
      method == 'startBackGesture' || method == 'updateBackGestureProgress'
      ? <String, Object?>{
          'touchOffset': <double>[8, 400],
          'progress': progress,
          'swipeEdge': SwipeEdge.left.index,
        }
      : null;
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    SystemChannels.backGesture.name,
    const StandardMethodCodec().encodeMethodCall(MethodCall(method, arguments)),
    (_) {},
  );
}
