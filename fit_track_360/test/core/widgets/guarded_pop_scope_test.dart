import 'package:fit_track_360/core/widgets/guarded_pop_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Abre una pantalla protegida sobre una base para poder volver.
Future<List<String>> _open(
  WidgetTester tester, {
  required ValueNotifier<bool> canPop,
}) async {
  final blocked = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ValueListenableBuilder<bool>(
                  valueListenable: canPop,
                  builder: (context, value, _) => GuardedPopScope(
                    canPop: value,
                    onBlockedPop: () => blocked.add('bloqueado'),
                    child: const Scaffold(body: Center(child: Text('Form'))),
                  ),
                ),
              ),
            ),
            child: const Text('Base'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Base'));
  await tester.pumpAndSettle();
  return blocked;
}

Future<void> _edgeSwipe(WidgetTester tester) async {
  await tester.dragFrom(const Offset(5, 300), const Offset(500, 0));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'iOS: con cambios, el gesto de borde avisa en lugar de bloquearse',
    (tester) async {
      final canPop = ValueNotifier(false);
      addTearDown(canPop.dispose);
      final blocked = await _open(tester, canPop: canPop);

      await _edgeSwipe(tester);

      expect(blocked, ['bloqueado']);
      expect(find.text('Form'), findsOneWidget);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets(
    'iOS: sin cambios, el gesto de borde regresa sin avisar',
    (tester) async {
      final canPop = ValueNotifier(true);
      addTearDown(canPop.dispose);
      final blocked = await _open(tester, canPop: canPop);

      await _edgeSwipe(tester);

      expect(blocked, isEmpty);
      expect(find.text('Base'), findsOneWidget);
      expect(find.text('Form'), findsNothing);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets(
    'iOS: un toque en el borde no cuenta como gesto de volver',
    (tester) async {
      final canPop = ValueNotifier(false);
      addTearDown(canPop.dispose);
      final blocked = await _open(tester, canPop: canPop);

      await tester.tapAt(const Offset(5, 300));
      await tester.pumpAndSettle();

      expect(blocked, isEmpty);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets('el botón atrás del sistema también avisa', (tester) async {
    final canPop = ValueNotifier(false);
    addTearDown(canPop.dispose);
    final blocked = await _open(tester, canPop: canPop);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(blocked, ['bloqueado']);
    expect(find.text('Form'), findsOneWidget);
  });

  testWidgets(
    'iOS: al dejar de tener cambios conserva el estado del contenido',
    (tester) async {
      final canPop = ValueNotifier(false);
      addTearDown(canPop.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<bool>(
            valueListenable: canPop,
            builder: (context, value, _) => GuardedPopScope(
              canPop: value,
              onBlockedPop: () {},
              child: const Scaffold(body: TextField()),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), 'texto');
      canPop.value = true;
      await tester.pump();

      expect(find.text('texto'), findsOneWidget);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );

  testWidgets(
    'iOS: con guardEdgeSwipe en false el gesto de borde no avisa',
    (tester) async {
      final blocked = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: GuardedPopScope(
            canPop: false,
            guardEdgeSwipe: false,
            onBlockedPop: () => blocked.add('bloqueado'),
            child: const Scaffold(body: Center(child: Text('Raíz'))),
          ),
        ),
      );

      await _edgeSwipe(tester);

      expect(blocked, isEmpty);
      expect(find.text('Raíz'), findsOneWidget);
    },
    variant: const TargetPlatformVariant(<TargetPlatform>{TargetPlatform.iOS}),
  );
}
