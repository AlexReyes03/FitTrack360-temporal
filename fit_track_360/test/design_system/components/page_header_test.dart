import 'package:fit_track_360/app/app.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/tokens/app_typography.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ds_test_harness.dart';

void main() {
  group('PageHeader', () {
    testWidgets('muestra título pageTitle, subtítulo y trailing', (
      tester,
    ) async {
      await tester.pumpWidget(
        dsHarness(
          PageHeader(
            title: 'Rutinas',
            subtitle: 'Tus planes de entrenamiento',
            trailing: const Icon(Icons.add, key: Key('trailing')),
            onBack: () {},
          ),
        ),
      );

      final title = tester.widget<Text>(find.text('Rutinas'));
      expect(title.style, AppTypography.pageTitle);
      expect(find.text('Tus planes de entrenamiento'), findsOneWidget);
      expect(find.byKey(const Key('trailing')), findsOneWidget);
    });

    testWidgets('el título se anuncia como encabezado', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        dsHarness(PageHeader(title: 'Perfil', onBack: () {})),
      );
      expect(
        tester.getSemantics(find.text('Perfil')),
        matchesSemantics(label: 'Perfil', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('botón Volver glass de 48 dp con tooltip y semántica', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        dsHarness(PageHeader(title: 'Perfil', onBack: () {})),
      );

      final back = find.byType(GlassBackButton);
      expect(back, findsOneWidget);
      expect(tester.getSize(back), const Size(48, 48));
      expect(find.byTooltip('Volver'), findsOneWidget);
      expect(
        tester.getSemantics(back),
        matchesSemantics(
          label: 'Volver',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      handle.dispose();
    });

    testWidgets('onBack reemplaza la navegación por defecto', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        dsHarness(PageHeader(title: 'Perfil', onBack: () => taps++)),
      );
      await tester.tap(find.byType(GlassBackButton));
      expect(taps, 1);
    });

    testWidgets('sin onBack hace pop si hay ruta previa', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: fitTrackDarkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        const Scaffold(body: PageHeader(title: 'Detalle')),
                  ),
                ),
                child: const Text('IR'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('IR'));
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsOneWidget);

      await tester.tap(find.byType(GlassBackButton));
      await tester.pumpAndSettle();
      expect(find.text('Detalle'), findsNothing);
      expect(find.text('IR'), findsOneWidget);
    });

    testWidgets('sin ruta previa usa onBackFallback', (tester) async {
      var fallbacks = 0;
      await tester.pumpWidget(
        dsHarness(
          PageHeader(title: 'Detalle', onBackFallback: () => fallbacks++),
        ),
      );
      await tester.tap(find.byType(GlassBackButton));
      await tester.pump();
      expect(fallbacks, 1);
      expect(find.text('Detalle'), findsOneWidget);
    });

    testWidgets(
      'singleLineTitle: una línea que se reduce sin partir la palabra',
      (tester) async {
        final handle = tester.ensureSemantics();
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          dsHarness(
            PageHeader(
              title: 'Entrenamiento en curso',
              singleLineTitle: true,
              onBack: () {},
            ),
          ),
        );

        final title = tester.widget<Text>(find.text('Entrenamiento en curso'));
        expect(title.maxLines, 1);
        expect(title.softWrap, isFalse);
        expect(title.style, AppTypography.pageTitle);
        expect(
          find.ancestor(
            of: find.text('Entrenamiento en curso'),
            matching: find.byWidgetPredicate(
              (w) => w is FittedBox && w.fit == BoxFit.scaleDown,
            ),
          ),
          findsOneWidget,
        );
        // Cabe en el ancho disponible (escalado), sin desbordar.
        expect(tester.takeException(), isNull);
        final header = tester.getRect(find.byType(PageHeader));
        final text = tester.getRect(find.text('Entrenamiento en curso'));
        expect(text.right, lessThanOrEqualTo(header.right + 0.5));
        expect(
          tester.getSemantics(find.text('Entrenamiento en curso')),
          matchesSemantics(label: 'Entrenamiento en curso', isHeader: true),
        );
        handle.dispose();
      },
    );

    testWidgets('por defecto el título puede ocupar dos líneas', (
      tester,
    ) async {
      await tester.pumpWidget(
        dsHarness(PageHeader(title: 'Perfil', onBack: () {})),
      );
      final title = tester.widget<Text>(find.text('Perfil'));
      expect(title.maxLines, 2);
      expect(
        find.ancestor(
          of: find.text('Perfil'),
          matching: find.byType(FittedBox),
        ),
        findsNothing,
      );
    });

    testWidgets(
      'H-16: con un encabezado alto «Volver» se alinea arriba con el título',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          dsHarness(
            PageHeader(
              title: 'Recupera tu contraseña con un título largo',
              subtitle:
                  'Escribe el correo con el que te registraste y te '
                  'enviaremos un enlace para crear una contraseña nueva. '
                  'Revisa también la carpeta de spam si no lo ves.',
              onBack: () {},
            ),
          ),
        );

        final header = tester.getRect(find.byType(PageHeader));
        final back = tester.getRect(find.byType(GlassBackButton));
        final title = tester.getRect(
          find.text('Recupera tu contraseña con un título largo'),
        );
        expect(header.height, greaterThan(GlassBackButton.size * 2));
        expect(back.top, header.top);
        expect(title.top, header.top);
      },
    );

    testWidgets(
      'H-16: con una línea el título sigue centrado con el botón de 48 dp',
      (tester) async {
        await tester.pumpWidget(
          dsHarness(PageHeader(title: 'Perfil', onBack: () {})),
        );
        final header = tester.getRect(find.byType(PageHeader));
        final back = tester.getRect(find.byType(GlassBackButton));
        final title = tester.getRect(find.text('Perfil'));
        expect(header.height, GlassBackButton.size);
        expect(back.center.dy, closeTo(header.center.dy, 0.5));
        expect(title.center.dy, closeTo(back.center.dy, 0.5));
      },
    );

    testWidgets('H-16: sin botón el alto es el del texto', (tester) async {
      await tester.pumpWidget(
        dsHarness(const PageHeader(title: 'Inicio', showBack: false)),
      );
      final header = tester.getRect(find.byType(PageHeader));
      final title = tester.getRect(find.text('Inicio'));
      expect(header.height, title.height);
    });

    testWidgets('H-16: trailing corto se centra con el botón', (tester) async {
      await tester.pumpWidget(
        dsHarness(
          PageHeader(
            title: 'Rutinas',
            onBack: () {},
            trailing: const SizedBox(
              key: Key('trailing'),
              width: 24,
              height: 24,
            ),
          ),
        ),
      );
      final back = tester.getRect(find.byType(GlassBackButton));
      final trailing = tester.getRect(find.byKey(const Key('trailing')));
      expect(trailing.center.dy, closeTo(back.center.dy, 0.5));
    });

    testWidgets('showBack: false oculta el botón Volver', (tester) async {
      await tester.pumpWidget(
        dsHarness(const PageHeader(title: 'Inicio', showBack: false)),
      );
      expect(find.byType(GlassBackButton), findsNothing);
      expect(find.byTooltip('Volver'), findsNothing);
    });
  });
}
