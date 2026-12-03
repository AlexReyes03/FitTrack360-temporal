// UX fase B, P4: Progreso en el design system (#221, #222, #223, #225, #226).
import 'package:fit_track_360/core/widgets/offline_banner.dart';
import 'package:fit_track_360/core/widgets/remote_state_views.dart';
import 'package:fit_track_360/design_system/components/page_header.dart';
import 'package:fit_track_360/design_system/components/secondary_button.dart';
import 'package:fit_track_360/design_system/components/status_banner.dart';
import 'package:fit_track_360/features/progress/data/progress_photo_session_store.dart';
import 'package:fit_track_360/features/progress/presentation/progress_page.dart';
import 'package:fit_track_360/features/progress/presentation/progress_photo_page.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_range_selector.dart';
import 'package:fit_track_360/features/progress/presentation/widgets/progress_status_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../settings/fakes.dart' show FakeConnectivityService;
import 'support/fake_progress_photos_repository.dart';

void main() {
  Widget wrap(Widget child) => MaterialApp(home: child);

  group('ProgressPage', () {
    testWidgets('usa PageHeader con título de encabezado y «Volver»', (
      tester,
    ) async {
      var back = 0;
      await tester.pumpWidget(
        wrap(
          ProgressPage(
            onBack: () => back++,
            connectivityService: FakeConnectivityService(),
          ),
        ),
      );

      expect(find.byType(PageHeader), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
      final title = tester.getSemantics(find.text('Progreso'));
      expect(title.flagsCollection.isHeader, isTrue);

      await tester.tap(find.byTooltip('Volver'));
      expect(back, 1);
    });

    testWidgets('sin conexión muestra el aviso y «Reintentar» recarga', (
      tester,
    ) async {
      var retries = 0;
      await tester.pumpWidget(
        wrap(
          ProgressPage(
            connectivityService: FakeConnectivityService(online: false),
            onRetryConnection: () => retries++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Reintentar conexión'));
      await tester.pumpAndSettle();
      expect(retries, 1);
    });

    testWidgets('con conexión no muestra el aviso', (tester) async {
      await tester.pumpWidget(
        wrap(ProgressPage(connectivityService: FakeConnectivityService())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sin conexión'), findsNothing);
    });

    testWidgets('las secciones usan los estados remotos comunes', (
      tester,
    ) async {
      var retried = 0;
      await tester.pumpWidget(
        wrap(
          ProgressPage(
            connectivityService: FakeConnectivityService(),
            chartStatus: ProgressSectionStatus.loading,
            historyStatus: ProgressSectionStatus.error,
            onRetryHistory: () => retried++,
          ),
        ),
      );

      expect(find.byType(RemoteLoadingView), findsOneWidget);
      final error = find.byType(RemoteErrorView);
      await tester.scrollUntilVisible(
        error,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(error, findsOneWidget);
      final retry = find.descendant(
        of: error,
        matching: find.byType(SecondaryButton),
      );
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      expect(retried, 1);
    });

    testWidgets('«Ver detalle» es un SecondaryButton de 48 dp', (tester) async {
      await tester.pumpWidget(
        wrap(
          ProgressPage(
            usePreviewData: true,
            connectivityService: FakeConnectivityService(),
            onComparePhotos: () {},
          ),
        ),
      );
      final button = find.widgetWithText(SecondaryButton, 'Ver detalle');
      await tester.scrollUntilVisible(
        button,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    });
  });

  group('ProgressRangeSelector', () {
    testWidgets('cada opción mide 48 dp y se anuncia como botón', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      ProgressRange? picked;
      await tester.pumpWidget(
        wrap(
          Scaffold(
            body: ProgressRangeSelector(
              selected: ProgressRange.d30,
              onSelected: (range) => picked = range,
            ),
          ),
        ),
      );

      for (final range in ProgressRange.values) {
        final option = find.byKey(Key('progress-range-${range.name}'));
        expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
      }

      expect(
        tester.getSemantics(find.byKey(const Key('progress-range-d30'))),
        matchesSemantics(
          label: ProgressRange.d30.description,
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
          isInMutuallyExclusiveGroup: true,
          hasTapAction: true,
        ),
      );

      await tester.tap(find.text('7 días'));
      expect(picked, ProgressRange.d7);
      handle.dispose();
    });
  });

  testWidgets('ProgressStatusBanner usa StatusBanner con su variante', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(
        const Scaffold(
          body: Column(
            children: [
              ProgressStatusBanner(
                message: 'Listo',
                tone: ProgressFeedbackTone.success,
              ),
              ProgressStatusBanner(
                message: 'Ojo',
                tone: ProgressFeedbackTone.warning,
              ),
              ProgressStatusBanner(
                message: 'Error',
                tone: ProgressFeedbackTone.error,
              ),
            ],
          ),
        ),
      ),
    );

    final variants = tester
        .widgetList<StatusBanner>(find.byType(StatusBanner))
        .map((banner) => banner.variant)
        .toList();
    expect(variants, [
      StatusBannerVariant.success,
      StatusBannerVariant.warning,
      StatusBannerVariant.danger,
    ]);
  });

  group('ProgressPhotoPage (/app/foto)', () {
    Widget photoPage(FakeConnectivityService connectivity) {
      return wrap(
        ProgressPhotoPage(
          photos: FakeProgressPhotosRepository(),
          photoSession: ProgressPhotoSessionStore(),
          connectivityService: connectivity,
          requestCameraPermission: () async => PermissionStatus.granted,
          cameraPermissionStatus: () async => PermissionStatus.granted,
          pickPhoto: (source) async => XFile('/tmp/progreso.jpg'),
        ),
      );
    }

    testWidgets('usa PageHeader y muestra el aviso sin conexión', (
      tester,
    ) async {
      await tester.pumpWidget(
        photoPage(FakeConnectivityService(online: false)),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PageHeader), findsOneWidget);
      expect(find.byType(IconButton), findsNothing);
      expect(find.byType(OfflineBanner), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
    });

    testWidgets('con conexión no muestra el aviso', (tester) async {
      await tester.pumpWidget(photoPage(FakeConnectivityService()));
      await tester.pumpAndSettle();

      expect(find.text('Sin conexión'), findsNothing);
    });
  });
}
