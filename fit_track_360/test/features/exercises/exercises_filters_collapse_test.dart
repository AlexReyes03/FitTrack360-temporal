import 'package:fit_track_360/features/exercises/presentation/widgets/exercise_filters.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';

import 'exercises_page_test.dart' show flush, pumpCatalogue;
import 'support/exercise_test_support.dart';

/// QA-16 (N-06): con un filtro activo, los desplegables se pliegan y la lista
/// recupera el espacio; «Filtros (N)» los vuelve a mostrar.
void main() {
  Future<List<Uri>> pumpWithResults(WidgetTester tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final urls = <Uri>[];
    await pumpCatalogue(
      tester,
      client: MockClient((request) async {
        urls.add(request.url);
        return jsonResponse(
          pageJson(
            List.generate(20, (i) => exerciseJson(id: '$i', name: 'E $i')),
            total: 163,
          ),
        );
      }),
    );
    await flush(tester);
    return urls;
  }

  Future<void> choosePecho(WidgetTester tester) async {
    await tester.tap(find.text('Todos').first);
    await flush(tester);
    await tester.tap(find.text('Pecho').last);
    await flush(tester);
  }

  testWidgets('sin filtros los desplegables están a la vista', (tester) async {
    await pumpWithResults(tester);

    expect(find.byType(ExerciseFilters), findsOneWidget);
    expect(find.text('Filtros'), findsOneWidget);
    expect(find.text('Limpiar filtros'), findsNothing);
  });

  testWidgets('al elegir un filtro se pliegan y la lista crece', (
    tester,
  ) async {
    final urls = await pumpWithResults(tester);
    final listTopBefore = tester.getTopLeft(find.text('163 resultados')).dy;

    await choosePecho(tester);

    expect(urls.last.queryParameters['bodyPart'], 'chest');
    expect(find.byType(ExerciseFilters), findsNothing);
    expect(find.text('Filtros (1)'), findsOneWidget);
    expect(find.text('Limpiar filtros'), findsOneWidget);
    // La lista empieza más arriba que con los desplegables abiertos.
    final listTopAfter = tester.getTopLeft(find.text('163 resultados')).dy;
    expect(listTopAfter, lessThan(listTopBefore));
  });

  testWidgets('«Filtros (1)» vuelve a abrirlos con el valor elegido', (
    tester,
  ) async {
    await pumpWithResults(tester);
    await choosePecho(tester);

    await tester.tap(find.text('Filtros (1)'));
    await flush(tester);

    expect(find.byType(ExerciseFilters), findsOneWidget);
    expect(find.text('Pecho'), findsOneWidget);

    await tester.tap(find.text('Filtros (1)'));
    await flush(tester);
    expect(find.byType(ExerciseFilters), findsNothing);
  });

  testWidgets('el botón dice al lector qué hace y cuántos filtros hay', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpWithResults(tester);
    expect(find.bySemanticsLabel('Ocultar filtros'), findsOneWidget);

    await choosePecho(tester);
    expect(find.bySemanticsLabel('Mostrar filtros, 1 activo'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('«Limpiar filtros» quita el contador', (tester) async {
    final urls = await pumpWithResults(tester);
    await choosePecho(tester);

    await tester.tap(find.text('Limpiar filtros'));
    await flush(tester);

    expect(urls.last.queryParameters.containsKey('bodyPart'), isFalse);
    expect(find.text('Filtros'), findsOneWidget);
    expect(find.text('Limpiar filtros'), findsNothing);
  });
}
