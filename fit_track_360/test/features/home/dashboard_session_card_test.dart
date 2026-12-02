import 'package:fit_track_360/features/home/presentation/widgets/dashboard_session_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, DashboardSessionData data) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardSessionCard(data: data, onPrimaryAction: () {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('QA-10: notas de 1000 caracteres no rompen la tarjeta', (
    tester,
  ) async {
    final notes = List.filled(250, 'nota').join(' ').substring(0, 1000);
    expect(notes, hasLength(1000));

    await pumpCard(
      tester,
      const DashboardSessionData(
        title: 'Tren superior',
        relativeDate: 'Hoy · 7:30',
        summary: 'Duración aproximada: 45 min',
        ctaLabel: 'Abrir entrenamiento',
      ),
    );
    final heightWithoutNotes = tester
        .getSize(find.byType(DashboardSessionCard))
        .height;

    await pumpCard(
      tester,
      DashboardSessionData(
        title: 'Tren superior',
        notes: notes,
        relativeDate: 'Hoy · 7:30',
        summary: 'Duración aproximada: 45 min',
        ctaLabel: 'Abrir entrenamiento',
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Tren superior'), findsOneWidget);
    expect(find.text('Abrir entrenamiento'), findsOneWidget);

    final notesText = tester.widget<Text>(
      find.byKey(const Key('dashboard-session-notes')),
    );
    expect(notesText.data, notes);
    expect(notesText.maxLines, 2);
    expect(notesText.overflow, TextOverflow.ellipsis);

    // Título y notas ocupan como mucho dos líneas cada uno.
    final notesHeight = tester
        .getSize(find.byKey(const Key('dashboard-session-notes')))
        .height;
    final titleHeight = tester
        .getSize(find.byKey(const Key('dashboard-session-title')))
        .height;
    expect(notesHeight, lessThan(40));
    expect(titleHeight, lessThan(50));
    // Las notas solo suman su espacio de dos líneas a la tarjeta.
    expect(
      tester.getSize(find.byType(DashboardSessionCard)).height,
      lessThanOrEqualTo(heightWithoutNotes + notesHeight + 4),
    );
  });

  testWidgets('QA-10: un título largo también se recorta a dos líneas', (
    tester,
  ) async {
    await pumpCard(
      tester,
      DashboardSessionData(
        title: 'Rutina ${'muy larga ' * 30}',
        relativeDate: 'Ayer · 18:00',
        summary: 'Sesión registrada',
        ctaLabel: 'Abrir entrenamiento',
      ),
    );

    expect(tester.takeException(), isNull);
    final title = tester.widget<Text>(
      find.byKey(const Key('dashboard-session-title')),
    );
    expect(title.maxLines, 2);
    expect(title.overflow, TextOverflow.ellipsis);
    expect(find.byKey(const Key('dashboard-session-notes')), findsNothing);
  });
}
