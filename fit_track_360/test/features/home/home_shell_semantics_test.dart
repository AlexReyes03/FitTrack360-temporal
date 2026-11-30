import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/home_shell_harness.dart';

/// Regresión de #256 sobre el shell real (no sobre widgets aislados): el header
/// con la campana entra al árbol de accesibilidad, ningún botón de Inicio se
/// anuncia dos veces y todos tienen área táctil de al menos 48 dp.
List<SemanticsData> _allNodes(WidgetTester tester) {
  final nodes = <SemanticsData>[];
  void visit(SemanticsNode node) {
    nodes.add(node.getSemanticsData());
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester
        .renderObject(find.byType(MaterialApp))
        .owner!
        .semanticsOwner!
        .rootSemanticsNode!,
  );
  return nodes;
}

/// Ventana alta para que todo Inicio quede en pantalla y en el árbol.
const _tall = Size(400, 2400);

void main() {
  testWidgets('el header del shell y la campana están en el árbol', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHomeShell(tester, dashboard: (_) async => dashboardResponse());

    expect(find.bySemanticsLabel('FITTRACK360'), findsOneWidget);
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
    // Las pestañas siguen en el árbol junto con el contenido de Inicio.
    expect(find.bySemanticsLabel('Comidas'), findsOneWidget);
    expect(find.bySemanticsLabel('Hola, Ana'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('ningún botón de Inicio repite su etiqueta', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHomeShell(
      tester,
      size: _tall,
      dashboard: (_) async => dashboardResponse(),
    );

    final nodes = _allNodes(tester);
    final labels = [
      for (final node in nodes)
        if (node.label.isNotEmpty) node.label,
    ];
    final buttons = [
      for (final node in nodes)
        if (node.flagsCollection.isButton && node.label.isNotEmpty) node.label,
    ];
    expect(
      buttons,
      containsAll(<String>[
        'Notificaciones',
        'Ver diario',
        'Iniciar entrenamiento',
        'Registrar peso',
        'Entrenar ahora\nRegistra tus series en vivo',
        'Rutinas\nEntrena con tus plantillas',
      ]),
    );
    for (final label in labels) {
      final lines = label.split('\n');
      expect(lines.toSet(), hasLength(lines.length), reason: 'repite: $label');
    }
    for (final button in buttons) {
      final title = button.split('\n').first;
      expect(
        labels.where((l) => l == button || l == title),
        hasLength(1),
        reason: '«$title» se anuncia más de una vez',
      );
    }
    handle.dispose();
  });

  testWidgets('los botones de Inicio cumplen el área táctil de 48 dp', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHomeShell(
      tester,
      size: _tall,
      dashboard: (_) async => dashboardResponse(),
    );

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
