import 'package:fit_track_360/features/progress/domain/body_weight_validation.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_checkin_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// QA-07 (#294): si la validación falla, el formulario se desplaza hasta el
/// primer campo con error para que el usuario lo vea.
void main() {
  Future<ScrollController> pumpCard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: controller,
            children: const [
              SizedBox(height: 600),
              ProgressCheckInCard(),
              SizedBox(height: 600),
            ],
          ),
        ),
      ),
    );
    return controller;
  }

  bool fullyVisible(WidgetTester tester, Finder finder) {
    final rect = tester.getRect(finder);
    return rect.top >= 0 && rect.bottom <= 500;
  }

  testWidgets('peso vacío: se desplaza al campo de peso', (tester) async {
    await pumpCard(tester);
    final weight = find.byKey(const Key('checkin-weight-field'));
    final save = find.text('Guardar check-in');

    await tester.scrollUntilVisible(save, 200);
    await tester.pumpAndSettle();
    expect(fullyVisible(tester, weight), isFalse);

    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.textContaining('Ingresa'), findsWidgets);
    expect(fullyVisible(tester, weight), isTrue);
  });

  testWidgets('peso válido y cintura inválida: se desplaza a la cintura', (
    tester,
  ) async {
    await pumpCard(tester);
    final weight = find.byKey(const Key('checkin-weight-field'));
    final waist = find.byKey(const Key('checkin-waist-field'));

    await tester.scrollUntilVisible(weight, 200);
    await tester.enterText(
      find.descendant(of: weight, matching: find.byType(EditableText)),
      '70',
    );
    await tester.enterText(
      find.descendant(of: waist, matching: find.byType(EditableText)),
      '0',
    );
    await tester.scrollUntilVisible(
      find.text('Guardar check-in'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    // Deja el botón arriba y los campos fuera de la vista.
    await tester.drag(find.byType(ListView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(fullyVisible(tester, waist), isFalse);

    await tester.tap(find.text('Guardar check-in'));
    await tester.pumpAndSettle();

    expect(find.text(kWaistInvalidError), findsOneWidget);
    expect(fullyVisible(tester, waist), isTrue);
  });
}
