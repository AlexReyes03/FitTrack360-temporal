import 'package:fit_track_360/features/home/presentation/widgets/dashboard_nutrition_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'QA-05: «Nutrición de hoy» usa los términos del glosario, no «Carbs»',
    (tester) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: DashboardNutritionCard(),
            ),
          ),
        ),
      );

      expect(find.text('Proteína'), findsOneWidget);
      expect(find.text('Carbohidratos'), findsOneWidget);
      expect(find.text('Grasa'), findsOneWidget);
      expect(find.text('Carbs'), findsNothing);
      expect(find.text('Grasas'), findsNothing);

      // En un tercio de la tarjeta la etiqueta se reduce en vez de partirse.
      final label = tester.renderObject<RenderParagraph>(
        find.text('Carbohidratos'),
      );
      expect(
        label.size.height,
        lessThan(label.getMinIntrinsicHeight(double.infinity) * 1.5),
      );
    },
  );
}
