import 'package:fit_track_360/features/home/presentation/widgets/app_shell_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/features/home/presentation/widgets/quick_actions_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regresión de #256: los botones de Inicio se anuncian una sola vez, la pill
/// tiene área táctil de 48 dp y la campana se anuncia como «Notificaciones».
Widget _host(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: Padding(padding: const EdgeInsets.all(16), child: child),
      ),
    ),
  );
}

Future<void> _expectTapTargets(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

void main() {
  group('botón compacto de Inicio (SecondaryButton)', () {
    testWidgets('se anuncia una vez como botón con su etiqueta', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(
          SecondaryButton(
            label: 'Ver diario',
            size: SecondaryButtonSize.compact,
            onPressed: () => taps++,
          ),
        ),
      );

      final node = tester.getSemantics(find.byType(SecondaryButton));
      expect(node.label, 'Ver diario');
      expect(
        node,
        matchesSemantics(
          label: 'Ver diario',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(find.bySemanticsLabel('Ver diario'), findsOneWidget);

      await tester.tap(find.text('Ver diario'));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('tiene un área táctil de al menos 48 dp', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          SecondaryButton(
            label: 'Mostrar mis pasos',
            icon: Icons.directions_walk_rounded,
            size: SecondaryButtonSize.compact,
            onPressed: () {},
          ),
        ),
      );

      final size = tester.getSize(find.byType(SecondaryButton));
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
      await _expectTapTargets(tester);
      handle.dispose();
    });

    testWidgets('un toque en el borde del área táctil también responde', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        _host(
          SecondaryButton(
            label: 'Reintentar',
            size: SecondaryButtonSize.compact,
            onPressed: () => taps++,
          ),
        ),
      );
      final rect = tester.getRect(find.byType(SecondaryButton));
      await tester.tapAt(Offset(rect.center.dx, rect.top + 2));
      expect(taps, 1);
    });
  });

  testWidgets('las tarjetas de QuickActionsRow usan una sola etiqueta', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        QuickActionsRow(
          title: null,
          actions: [
            QuickActionItem(
              label: 'Entrenar ahora',
              subtitle: 'Registra tus series en vivo',
              icon: Icons.timer_outlined,
              onTap: () {},
            ),
            QuickActionItem(
              label: 'Rutinas',
              subtitle: 'Entrena con tus plantillas',
              icon: Icons.list_alt_rounded,
              onTap: () {},
            ),
          ],
        ),
      ),
    );

    final node = tester.getSemantics(
      find
          .ancestor(
            of: find.text('Entrenar ahora'),
            matching: find.byType(Semantics),
          )
          .first,
    );
    expect(node.label, 'Entrenar ahora\nRegistra tus series en vivo');
    expect(
      find.bySemanticsLabel('Rutinas\nEntrena con tus plantillas'),
      findsOneWidget,
    );
    await _expectTapTargets(tester);
    handle.dispose();
  });

  group('AppShellHeader', () {
    testWidgets('la campana se anuncia como «Notificaciones», botón', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(AppShellHeader(unreadCount: 0, onNotificationsTap: () {})),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Notificaciones')),
        matchesSemantics(
          label: 'Notificaciones',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      await _expectTapTargets(tester);
      handle.dispose();
    });

    testWidgets('con avisos sin leer anuncia el conteo una sola vez', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        _host(AppShellHeader(unreadCount: 3, onNotificationsTap: () => taps++)),
      );

      final node = tester.getSemantics(find.bySemanticsLabel('Notificaciones'));
      expect(node.label, 'Notificaciones');
      expect(node.value, '3 sin leer');
      expect(find.bySemanticsLabel(RegExp('^3')), findsNothing);

      tester.semantics.tap(find.semantics.byLabel('Notificaciones'));
      expect(taps, 1);
      handle.dispose();
    });
  });
}
