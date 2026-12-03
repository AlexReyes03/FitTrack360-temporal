import 'package:fit_track_360/core/format/app_format.dart';
import 'package:fit_track_360/core/units/measurement_units.dart';
import 'package:fit_track_360/features/home/presentation/app_shell_page.dart';
import 'package:fit_track_360/features/home/presentation/widgets/glass_bottom_nav_bar.dart';
import 'package:fit_track_360/features/notifications/domain/app_notification.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_checkin_card.dart';
import 'package:fit_track_360/features/settings/domain/profile_validation.dart';
import 'package:fit_track_360/features/workouts/presentation/widgets/tracker_location_section.dart';
import 'package:fit_track_360/features/workouts/presentation/workout_detail_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-13 (#337): copy y formatos de la QA7 según `docs/copy/glosario.md`.
void main() {
  const kg = MeasurementUnits();
  const lb = MeasurementUnits(weight: WeightUnit.lb);

  group('H-07 · signo menos tipográfico', () {
    test('AppFormat.minus es U+2212', () {
      expect(AppFormat.minus, '−');
      expect(AppFormat.minus, isNot('-'));
    });

    test('signOf y signedNumber', () {
      expect(AppFormat.signOf(3), '+');
      expect(AppFormat.signOf(-3), '−');
      expect(AppFormat.signOf(0), '');
      expect(AppFormat.signedNumber(1200), '+1,200');
      expect(AppFormat.signedNumber(-7.3), '−7.3');
      expect(AppFormat.signedNumber(0), '0');
      expect(AppFormat.signedNumber(-0.01), '0');
    });

    test('las diferencias del detalle de sesión usan el mismo signo', () {
      expect(formatIntDelta(-1200), '−1,200');
      expect(formatIntDelta(3), '+3');
      expect(formatIntDelta(0), '0');
    });

    test('Progreso: «0 lb» sin decimal sobrante y «−7.3 lb»', () {
      expect(lb.formatWeightDelta(0), '0 lb');
      expect(lb.formatWeightDelta(-3.311), '−7.3 lb');
      expect(kg.formatWeightDelta(0.4), '+0.4 kg');
    });
  });

  group('H-07 · fecha y hora del detalle de sesión', () {
    test('«3 dic 2026, 11:55» en lugar de «03/12/2026 11:55»', () {
      final value = DateTime(2026, 12, 3, 11, 55);
      expect(formatDateTime(value), '3 dic 2026, 11:55');
      expect(formatDateTime(value), AppFormat.dateTime(value));
      expect(formatDateTime(DateTime(2026, 12, 2, 4)), '2 dic 2026, 4:00');
    });
  });

  group('H-07 · separador de miles', () {
    test('resultados del catálogo', () {
      expect(
        AppFormat.count(1324, 'resultado', 'resultados'),
        '1,324 resultados',
      );
      expect(AppFormat.count(1, 'resultado', 'resultados'), '1 resultado');
    });

    test('meta de calorías del Perfil', () {
      expect(AppFormat.kcal(2000), '2,000 kcal');
    });

    test('cota de peso del tracker y del editor', () {
      expect(kg.maxWeightLabel(1000), '1,000 kg');
      expect(lb.maxWeightLabel(1000), '2,204.6 lb');
      // El texto para campos editables sigue sin coma (se parsea).
      expect(kg.maxWeightInputText(1000), '1000');
    });

    test('mensajes de validación del Perfil', () {
      expect(
        validateCalorieGoal(0),
        'La meta de calorías debe estar entre 1 y 20,000.',
      );
      expect(validateMacro(-1), 'El macro debe estar entre 0 y 2,000 g.');
      expect(
        validateRestSeconds(0),
        'El descanso debe estar entre 1 y 3,600 segundos.',
      );
    });
  });

  group('H-06 · avisos SYSTEM', () {
    AppNotification parse(String type) => AppNotification.fromJson({
      'id': 1,
      'title': 'Te damos la bienvenida a FitTrack360',
      'message': 'Empieza registrando tu primera sesión de entrenamiento.',
      'type': type,
      'is_read': false,
      'created_at': '2026-12-03T10:00:00.000Z',
    });

    test('no se muestran como «Recordatorio»', () {
      final notification = parse('SYSTEM');
      expect(notification.type, AppNotificationType.system);
      expect(notification.type.label, 'Aviso general');
      expect(notification.type.apiValue, 'system');
    });

    test('los recordatorios siguen igual', () {
      expect(parse('REMINDER').type.label, 'Recordatorio');
    });
  });

  group('H-05 · pestaña de Entrenamientos', () {
    test('la etiqueta corta tiene nombre accesible completo', () {
      final tab = appShellDestinations[1];
      expect(tab.label, 'Entrenos');
      expect(tab.tooltip, 'Entrenamientos');
      // Ninguna otra pestaña necesita nombre largo.
      for (final destination in appShellDestinations) {
        if (destination == tab) continue;
        expect(destination.tooltip, isNull, reason: destination.label);
      }
    });

    testWidgets('el lector de pantalla dice «Entrenamientos»', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: GlassBottomNavBar(
              destinations: appShellDestinations,
              selectedIndex: 0,
              onDestinationSelected: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Entrenos'), findsOneWidget);
      expect(find.bySemanticsLabel('Entrenamientos'), findsOneWidget);
      expect(find.bySemanticsLabel('Entrenos'), findsNothing);
      handle.dispose();
    });
  });

  group('H-09 · placeholders que caben en un iPhone de 393 pt', () {
    // La fuente de pruebas (cuadros del mismo ancho) es más ancha que la del
    // sistema: si el placeholder cabe aquí, en el dispositivo sobra espacio.
    Future<void> pumpAtIphone(WidgetTester tester, Widget child) async {
      await tester.binding.setSurfaceSize(const Size(393, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: child,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    void expectNotTruncated(WidgetTester tester, String text) {
      final finder = find.text(text);
      expect(finder, findsOneWidget, reason: text);
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }

    testWidgets('zona manual del tracker', (tester) async {
      await pumpAtIphone(
        tester,
        TrackerLocationSection(
          mode: TrackerLocationMode.manualZone,
          manualZoneController: TextEditingController(),
        ),
      );
      expectNotTruncated(tester, 'Ej. Gimnasio Norte');
    });

    testWidgets('notas de Progreso y descripción con punto final', (
      tester,
    ) async {
      await pumpAtIphone(tester, const ProgressCheckInCard());
      expectNotTruncated(tester, 'Ej. En ayunas');
      // H-14: oración completa con punto final.
      expect(
        find.text('Registra tu peso, una nota breve y una foto opcional.'),
        findsOneWidget,
      );
    });
  });
}
