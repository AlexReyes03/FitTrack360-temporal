import 'dart:io';

import 'package:fit_track_360/core/async_state.dart';
import 'package:fit_track_360/core/network/api_client.dart';
import 'package:fit_track_360/features/progress/domain/body_metric.dart';
import 'package:fit_track_360/features/progress/domain/progress_metric_errors.dart';
import 'package:fit_track_360/features/progress/data/progress_photo_session_store.dart';
import 'package:fit_track_360/features/progress/domain/progress_photo_errors.dart';
import 'package:fit_track_360/features/progress/domain/progress_photo_meta.dart';
import 'package:fit_track_360/features/progress/presentation/progress_view_model.dart';
import 'package:fit_track_360/features/progress/presentation/state/progress_view_state.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_progress_metrics_repository.dart';
import 'support/fake_progress_photos_repository.dart';

const _draft = ProgressCheckInDraft(
  weightKg: 74.2,
  notesText: '',
  hasPhotoSelected: false,
);

final DateTime _now = DateTime.utc(2026, 11, 22, 12);

File _photo(String name) => File('${Directory.systemTemp.path}/$name');

ProgressViewModel _metricsVm(
  FakeProgressMetricsRepository metrics, {
  FakeProgressPhotosRepository? photos,
}) {
  return ProgressViewModel(
    photos: photos ?? FakeProgressPhotosRepository(),
    metrics: metrics,
    clock: () => _now,
  );
}

ProgressSeries _series(List<ProgressSeriesPoint> points) {
  return ProgressSeries(
    from: null,
    to: null,
    count: points.length,
    latest: null,
    points: points,
  );
}

void main() {
  test('métricas quedan empty por bloqueo #122', () {
    final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());

    expect(vm.chartStatus, ProgressSectionStatus.empty);
    expect(vm.historyStatus, ProgressSectionStatus.empty);
    expect(vm.chartAsync, isA<AsyncEmpty>());
    expect(vm.historyAsync, isA<AsyncEmpty>());
    expect(vm.chartData.points, isEmpty);
    expect(vm.historyEntries, isEmpty);

    vm.setRange(ProgressRange.y1);
    expect(vm.range, ProgressRange.y1);
    expect(vm.chartStatus, ProgressSectionStatus.empty);

    vm.dispose();
  });

  test('reintentar recarga métricas aunque el rango no cambie', () {
    final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());
    var notifications = 0;
    vm.addListener(() => notifications++);

    vm.setRange(vm.range);
    expect(notifications, 0, reason: 'mismo rango sin forzar no recarga');

    vm.reloadMetrics();
    expect(notifications, greaterThan(0));
    expect(vm.chartStatus, ProgressSectionStatus.empty);
    expect(vm.historyStatus, ProgressSectionStatus.empty);

    vm.dispose();
  });

  test('check-in sin foto dice que el peso aún no se guarda', () async {
    final repo = FakeProgressPhotosRepository();
    final vm = ProgressViewModel(photos: repo);

    await vm.submitCheckIn(_draft);

    expect(vm.checkInFeedback, contains('aún no se guarda'));
    // Sin referencias internas a issues en el copy visible.
    expect(vm.checkInFeedback, isNot(contains('#')));
    expect(vm.checkInFeedback, isNot(contains('listo para guardar')));
    expect(repo.uploaded, isEmpty);
    expect(vm.sessionPhotos, isEmpty);

    vm.dispose();
  });

  test('check-in con foto sube y arma comparación de sesión', () async {
    final repo = FakeProgressPhotosRepository();
    final vm = ProgressViewModel(photos: repo);

    vm.selectPendingPhoto(_photo('a.jpg'), label: 'selfie.jpg');
    await vm.submitCheckIn(_draft);

    expect(repo.uploaded, hasLength(1));
    expect(vm.sessionPhotos, hasLength(1));
    expect(vm.comparisonStatus, ProgressSectionStatus.data);
    expect(vm.checkInFeedback, contains('Foto guardada'));
    expect(vm.checkInFeedback, contains('aún no se guarda'));
    expect(vm.selectedCheckInPhotoLabel, isNull);

    vm.selectPendingPhoto(_photo('b.jpg'), label: 'selfie2.jpg');
    await vm.submitCheckIn(_draft);

    expect(vm.sessionPhotos, hasLength(2));
    expect(vm.sessionComparison!.initial!.id, 'ph-1');
    expect(vm.sessionComparison!.current!.id, 'ph-2');

    vm.dispose();
  });

  test('sesión expirada al subir marca sessionExpired', () async {
    final vm = ProgressViewModel(
      photos: FakeProgressPhotosRepository(
        uploadError: const SessionExpiredException(),
      ),
    );
    vm.selectPendingPhoto(_photo('a.jpg'), label: 'a.jpg');

    await vm.submitCheckIn(_draft);

    expect(vm.sessionExpired, isTrue);
    expect(vm.isSubmittingCheckIn, isFalse);
    vm.dispose();
  });

  test('error de validación de foto se muestra sin tumbar el VM', () async {
    final vm = ProgressViewModel(
      photos: FakeProgressPhotosRepository(
        uploadError: const ProgressPhotoValidationException('Formato raro'),
      ),
    );
    vm.selectPendingPhoto(_photo('a.jpg'), label: 'a.jpg');

    await vm.submitCheckIn(_draft);

    expect(vm.checkInFeedback, 'Formato raro');
    vm.dispose();
  });

  test('reintentar comparación recalcula los slots de la sesión', () async {
    final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());
    await vm.uploadProgressPhoto(_photo('a.jpg'));
    vm.comparisonStatus = ProgressSectionStatus.error;

    vm.refreshComparison();

    expect(vm.comparisonStatus, ProgressSectionStatus.data);
    expect(vm.initialPhotoSlot, isNotNull);
    vm.dispose();
  });

  test('delete 404 de foto ajena no tumba el VM', () async {
    final vm = ProgressViewModel(
      photos: FakeProgressPhotosRepository(
        deleteError: const ProgressPhotoUnavailableException(),
      ),
    );

    await expectLater(
      vm.deletePhoto('ajena'),
      throwsA(isA<ProgressPhotoUnavailableException>()),
    );

    vm.dispose();
  });

  group('métricas reales', () {
    const rangeCases = [
      (ProgressRange.d7, '2026-11-16'),
      (ProgressRange.d30, '2026-10-24'),
      (ProgressRange.d90, '2026-08-25'),
      (ProgressRange.y1, '2025-11-23'),
    ];

    for (final (range, from) in rangeCases) {
      test('el rango ${range.label} consulta $from a 2026-11-22', () async {
        final metrics = FakeProgressMetricsRepository();
        final vm = _metricsVm(metrics);

        vm.setRange(range);
        await vm.reloadMetrics();

        expect(metrics.seriesRequests.last, (from: from, to: '2026-11-22'));
        // El historial pide 10 días de margen para la diferencia semanal.
        final historyFrom = DateTime.parse(from)
            .subtract(const Duration(days: 10))
            .toIso8601String()
            .substring(0, 10);
        expect(metrics.historyRequests.last, (
          from: historyFrom,
          to: '2026-11-22',
        ));

        vm.dispose();
      });
    }

    test('calcula peso actual, delta, promedio y puntos de la serie', () async {
      final metrics = FakeProgressMetricsRepository(
        series: _series([
          sampleSeriesPoint(
            id: 'm1',
            measuredAt: DateTime.utc(2026, 11, 16, 12),
            weightKg: 70,
          ),
          sampleSeriesPoint(
            id: 'm2',
            measuredAt: DateTime.utc(2026, 11, 19, 12),
            weightKg: 72,
          ),
          sampleSeriesPoint(
            id: 'm3',
            measuredAt: DateTime.utc(2026, 11, 22, 12),
            weightKg: 71,
          ),
        ]),
        history: [
          sampleBodyMetric(
            id: 'm3',
            measuredAt: DateTime.utc(2026, 11, 22, 12),
            weightKg: 71,
            bodyFatPercent: 18.2,
            waistCm: 81.5,
          ),
          sampleBodyMetric(
            id: 'm2',
            measuredAt: DateTime.utc(2026, 11, 19, 12),
            weightKg: 72,
          ),
          sampleBodyMetric(
            id: 'm1',
            measuredAt: DateTime.utc(2026, 11, 16, 12),
            weightKg: 70,
          ),
        ],
      );
      final vm = _metricsVm(metrics);

      await vm.reloadMetrics();

      expect(vm.chartStatus, ProgressSectionStatus.data);
      expect(vm.chartData.currentWeightKg, 71);
      expect(vm.chartData.periodDeltaKg, closeTo(1, 1e-9));
      expect(vm.chartData.averageWeightKg, closeTo(71, 1e-9));
      expect(vm.chartData.points.map((point) => point.weightKg), [70, 72, 71]);

      vm.dispose();
    });

    test(
      'historial calcula diferencia semanal y nota de indicadores',
      () async {
        final metrics = FakeProgressMetricsRepository(
          history: [
            sampleBodyMetric(
              id: 'm3',
              measuredAt: DateTime.utc(2026, 11, 22, 12),
              weightKg: 71,
              bodyFatPercent: 18.2,
              waistCm: 81.5,
            ),
            sampleBodyMetric(
              id: 'm2',
              measuredAt: DateTime.utc(2026, 11, 19, 12),
              weightKg: 72,
            ),
            sampleBodyMetric(
              id: 'm1',
              measuredAt: DateTime.utc(2026, 11, 16, 12),
              weightKg: 70,
            ),
          ],
        );
        final vm = _metricsVm(metrics);

        await vm.reloadMetrics();

        expect(vm.historyStatus, ProgressSectionStatus.data);
        expect(vm.historyEntries, hasLength(3));
        expect(vm.historyEntries[0].weightKg, 71);
        expect(vm.historyEntries[0].weeklyDiffKg, closeTo(1, 1e-9));
        // m2 (19 nov) no tiene medición a ±3 días del 12 nov: es «Base».
        expect(vm.historyEntries[1].weeklyDiffKg, isNull);
        expect(vm.historyEntries[2].weeklyDiffKg, isNull);
        expect(vm.historyEntries[0].note, contains('Grasa: 18.2%'));
        expect(vm.historyEntries[0].note, contains('Cintura: 81.5 cm'));

        vm.dispose();
      },
    );

    test('sin puntos deja gráfica e historial vacíos', () async {
      final vm = _metricsVm(FakeProgressMetricsRepository());

      await vm.reloadMetrics();

      expect(vm.chartStatus, ProgressSectionStatus.empty);
      expect(vm.historyStatus, ProgressSectionStatus.empty);
      expect(vm.chartAsync, isA<AsyncEmpty>());
      expect(vm.historyAsync, isA<AsyncEmpty>());

      vm.dispose();
    });

    test('mientras carga expone loading y luego data', () async {
      final metrics = FakeProgressMetricsRepository(
        series: _series([
          sampleSeriesPoint(
            measuredAt: DateTime.utc(2026, 11, 22, 12),
            weightKg: 71,
          ),
        ]),
        history: [
          sampleBodyMetric(
            measuredAt: DateTime.utc(2026, 11, 22, 12),
            weightKg: 71,
          ),
        ],
      );
      final vm = _metricsVm(metrics);

      final loading = vm.reloadMetrics();

      expect(vm.chartStatus, ProgressSectionStatus.loading);
      expect(vm.historyStatus, ProgressSectionStatus.loading);
      expect(vm.chartAsync, isA<AsyncLoading>());

      await loading;

      expect(vm.chartStatus, ProgressSectionStatus.data);
      expect(vm.historyStatus, ProgressSectionStatus.data);

      vm.dispose();
    });

    test('un error de red deja gráfica e historial en error', () async {
      final metrics = FakeProgressMetricsRepository(
        seriesError: Exception('sin red'),
      );
      final vm = _metricsVm(metrics);

      await vm.reloadMetrics();

      expect(vm.chartStatus, ProgressSectionStatus.error);
      expect(vm.historyStatus, ProgressSectionStatus.error);
      expect(vm.chartAsync, isA<AsyncError>());
      expect(vm.historyAsync, isA<AsyncError>());

      vm.dispose();
    });

    test('sesión expirada al cargar marca sessionExpired', () async {
      final metrics = FakeProgressMetricsRepository(
        seriesError: const SessionExpiredException(),
      );
      final vm = _metricsVm(metrics);

      await vm.reloadMetrics();

      expect(vm.sessionExpired, isTrue);
      expect(vm.chartStatus, ProgressSectionStatus.error);

      vm.dispose();
    });

    test(
      'check-in de solo métrica crea, recarga y guarda nota local',
      () async {
        final metrics = FakeProgressMetricsRepository();
        final photos = FakeProgressPhotosRepository();
        final vm = _metricsVm(metrics, photos: photos);

        await vm.submitCheckIn(
          const ProgressCheckInDraft(
            weightKg: 74.2,
            notesText: 'Buen descanso',
            hasPhotoSelected: false,
            bodyFatPercent: 18.2,
            waistCm: 81.5,
          ),
        );

        expect(metrics.created, hasLength(1));
        expect(metrics.created.single.measuredAt, _now);
        expect(metrics.created.single.weightKg, 74.2);
        expect(metrics.created.single.bodyFatPercent, 18.2);
        expect(metrics.created.single.waistCm, 81.5);
        expect(photos.uploaded, isEmpty);
        expect(vm.checkInFeedback, 'Medición registrada correctamente.');
        expect(vm.isSubmittingCheckIn, isFalse);
        expect(vm.chartStatus, ProgressSectionStatus.data);
        expect(vm.chartData.currentWeightKg, 74.2);
        expect(vm.historyEntries.first.note, contains('Buen descanso'));
        expect(vm.historyEntries.first.note, contains('Grasa: 18.2%'));

        vm.dispose();
      },
    );

    test('editar el formulario borra el aviso del último check-in', () async {
      final vm = _metricsVm(
        FakeProgressMetricsRepository(),
        photos: FakeProgressPhotosRepository(),
      );
      await vm.submitCheckIn(_draft);
      expect(vm.checkInFeedback, 'Medición registrada correctamente.');
      var notified = 0;
      vm.addListener(() => notified++);

      vm.clearCheckInFeedback();

      expect(vm.checkInFeedback, isNull);
      expect(notified, 1);
      vm.clearCheckInFeedback();
      expect(notified, 1, reason: 'sin aviso no vuelve a notificar');
      vm.dispose();
    });

    test('check-in con foto vincula metricId y muestra el peso real', () async {
      final metrics = FakeProgressMetricsRepository();
      final photos = FakeProgressPhotosRepository();
      final vm = _metricsVm(metrics, photos: photos);

      vm.selectPendingPhoto(_photo('a.jpg'), label: 'a.jpg');
      await vm.submitCheckIn(_draft);

      expect(metrics.created, hasLength(1));
      expect(photos.uploadedMetricIds, ['metric-1']);
      expect(vm.sessionPhotos, hasLength(1));
      expect(vm.initialPhotoSlot!.weightLabel, '74.2 kg');
      expect(vm.currentPhotoSlot, isNull);
      expect(vm.selectedCheckInPhotoLabel, isNull);
      expect(vm.checkInFeedback, 'Medición registrada correctamente.');

      vm.selectPendingPhoto(_photo('b.jpg'), label: 'b.jpg');
      await vm.submitCheckIn(
        const ProgressCheckInDraft(
          weightKg: 73.8,
          notesText: '',
          hasPhotoSelected: true,
        ),
      );

      expect(photos.uploadedMetricIds, ['metric-1', 'metric-2']);
      expect(vm.initialPhotoSlot!.weightLabel, '74.2 kg');
      expect(vm.currentPhotoSlot!.weightLabel, '73.8 kg');
      expect(vm.sessionComparison!.initial!.id, 'ph-1');
      expect(vm.sessionComparison!.current!.id, 'ph-2');

      vm.dispose();
    });

    test('validación del API se muestra en el formulario', () async {
      final metrics = FakeProgressMetricsRepository(
        createError: const ProgressMetricValidationException('Peso inválido'),
      );
      final vm = _metricsVm(metrics);

      await vm.submitCheckIn(_draft);

      expect(vm.checkInFeedback, 'Peso inválido');
      expect(vm.isSubmittingCheckIn, isFalse);

      vm.dispose();
    });

    test('404 al crear se muestra sin filtrar existencia', () async {
      final metrics = FakeProgressMetricsRepository(
        createError: const ProgressMetricNotFoundException(),
      );
      final vm = _metricsVm(metrics);

      await vm.submitCheckIn(_draft);

      expect(vm.checkInFeedback, 'Métrica no disponible');

      vm.dispose();
    });

    test(
      'sesión expirada al crear marca sessionExpired sin aviso extra',
      () async {
        final metrics = FakeProgressMetricsRepository(
          createError: const SessionExpiredException(),
        );
        final vm = _metricsVm(metrics);

        await vm.submitCheckIn(_draft);

        expect(vm.sessionExpired, isTrue);
        // La app ya redirige a iniciar sesión; no se muestra además un error.
        expect(vm.checkInFeedback, isNull);

        vm.dispose();
      },
    );

    test('si falla la foto la métrica ya quedó creada', () async {
      final metrics = FakeProgressMetricsRepository();
      final photos = FakeProgressPhotosRepository(
        uploadError: const ProgressPhotoValidationException('Formato raro'),
      );
      final vm = _metricsVm(metrics, photos: photos);
      vm.selectPendingPhoto(_photo('a.jpg'), label: 'a.jpg');

      await vm.submitCheckIn(_draft);

      expect(metrics.created, hasLength(1));
      expect(vm.sessionPhotos, isEmpty);
      expect(vm.checkInFeedback, contains('Tu peso se guardó'));
      expect(vm.checkInFeedback, contains('Formato raro'));
      // La métrica cuenta como guardada: el formulario se limpia, la foto
      // fallida se descarta y el historial se recarga para no duplicarla.
      expect(vm.checkInSavedCount, 1);
      expect(vm.selectedCheckInPhotoLabel, isNull);
      expect(metrics.historyRequests, isNotEmpty);

      vm.dispose();
    });

    test('un error al crear no cuenta como métrica guardada', () async {
      final metrics = FakeProgressMetricsRepository(
        createError: const ProgressMetricValidationException('Peso inválido'),
      );
      final vm = _metricsVm(metrics);

      await vm.submitCheckIn(_draft);

      expect(vm.checkInSavedCount, 0);

      vm.dispose();
    });

    test(
      'ignora un segundo envío mientras el primero sigue en curso',
      () async {
        final metrics = FakeProgressMetricsRepository();
        final vm = _metricsVm(metrics);

        final first = vm.submitCheckIn(_draft);
        final second = vm.submitCheckIn(_draft);
        await Future.wait([first, second]);

        expect(metrics.created, hasLength(1));

        vm.dispose();
      },
    );

    test(
      'sin medición a ±3 días de hace una semana no hay diferencia',
      () async {
        final metrics = FakeProgressMetricsRepository(
          history: [
            sampleBodyMetric(
              id: 'm2',
              measuredAt: DateTime.utc(2026, 11, 22, 12),
              weightKg: 73.8,
            ),
            sampleBodyMetric(
              id: 'm1',
              measuredAt: DateTime.utc(2026, 11, 22, 8),
              weightKg: 74.2,
            ),
          ],
        );
        final vm = _metricsVm(metrics);

        await vm.reloadMetrics();

        expect(vm.historyEntries, hasLength(2));
        expect(vm.historyEntries[0].weeklyDiffKg, isNull);

        vm.dispose();
      },
    );

    test('la entrada más antigua del rango se compara con el margen', () async {
      final metrics = FakeProgressMetricsRepository(
        history: [
          sampleBodyMetric(
            id: 'm2',
            measuredAt: DateTime.utc(2026, 11, 20, 12),
            weightKg: 73,
          ),
          sampleBodyMetric(
            id: 'm1',
            measuredAt: DateTime.utc(2026, 11, 13, 12),
            weightKg: 74,
          ),
        ],
      );
      final vm = _metricsVm(metrics);
      vm.setRange(ProgressRange.d7);
      await vm.reloadMetrics();

      // m1 (13 nov) queda fuera del rango 7d pero sirve de referencia.
      expect(vm.historyEntries, hasLength(1));
      expect(vm.historyEntries[0].weeklyDiffKg, closeTo(-1, 1e-9));

      vm.dispose();
    });
  });

  group('#229 fotos y feedback', () {
    ProgressPhotoMeta meta(String id, int minute) => ProgressPhotoMeta(
      id: id,
      mimeType: 'image/jpeg',
      sizeBytes: 12,
      width: 1,
      height: 1,
      createdAt: DateTime.utc(2026, 11, 20, 12, minute),
    );

    test('con una sola foto la comparación lleva la foto inicial', () async {
      final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());
      await vm.uploadProgressPhoto(_photo('a.jpg'));

      final comparison = vm.sessionComparison;
      expect(comparison, isNotNull);
      expect(comparison!.isEmpty, isFalse);
      expect(comparison.initial!.id, 'ph-1');
      expect(comparison.current, isNull);

      vm.dispose();
    });

    test('sin fotos no hay comparación', () {
      final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());
      expect(vm.sessionComparison, isNull);
      vm.dispose();
    });

    test('una foto subida fuera de Progreso aparece sin recargar', () {
      final store = ProgressPhotoSessionStore();
      final vm = ProgressViewModel(
        photos: FakeProgressPhotosRepository(),
        photoSession: store,
      );
      var notifications = 0;
      vm.addListener(() => notifications++);

      store.add(meta('ext-1', 1));

      expect(notifications, greaterThan(0));
      expect(vm.sessionPhotos.map((p) => p.id), ['ext-1']);
      expect(vm.comparisonStatus, ProgressSectionStatus.data);
      expect(vm.initialPhotoSlot, isNotNull);
      expect(vm.sessionComparison!.initial!.id, 'ext-1');

      store.add(meta('ext-2', 2));
      expect(vm.sessionComparison!.current!.id, 'ext-2');
      expect(vm.currentPhotoSlot, isNotNull);
      // La tarjeta necesita el id para cargar la miniatura real.
      expect(vm.initialPhotoSlot!.photoId, 'ext-1');
      expect(vm.currentPhotoSlot!.photoId, 'ext-2');

      vm.dispose();
      // Tras dispose el VM ya no escucha el store.
      store.add(meta('ext-3', 3));
    });

    test('las fotos del check-in quedan en el store compartido', () async {
      final store = ProgressPhotoSessionStore();
      final vm = ProgressViewModel(
        photos: FakeProgressPhotosRepository(),
        metrics: FakeProgressMetricsRepository(),
        photoSession: store,
        clock: () => _now,
      );
      vm.selectPendingPhoto(_photo('a.jpg'), label: 'a.jpg');

      await vm.submitCheckIn(_draft);

      expect(store.photos.map((p) => p.id), ['ph-1']);
      vm.dispose();
    });

    test('borrar una foto la quita del store', () async {
      final store = ProgressPhotoSessionStore();
      final vm = ProgressViewModel(
        photos: FakeProgressPhotosRepository(),
        photoSession: store,
      );
      await vm.uploadProgressPhoto(_photo('a.jpg'));

      await vm.deletePhoto('ph-1');

      expect(store.photos, isEmpty);
      expect(vm.comparisonStatus, ProgressSectionStatus.empty);
      vm.dispose();
    });

    test('expone el archivo pendiente y lo quita', () {
      final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());
      final file = _photo('a.jpg');

      vm.selectPendingPhoto(file, label: 'a.jpg');
      expect(vm.pendingPhotoFile, file);

      vm.clearPendingPhoto();
      expect(vm.pendingPhotoFile, isNull);
      expect(vm.selectedCheckInPhotoLabel, isNull);
      vm.dispose();
    });

    test('check-in correcto marca el feedback como éxito', () async {
      final vm = _metricsVm(FakeProgressMetricsRepository());
      await vm.submitCheckIn(_draft);
      expect(vm.checkInFeedbackTone, ProgressFeedbackTone.success);
      vm.dispose();
    });

    test(
      'peso guardado con foto fallida marca el feedback como aviso',
      () async {
        final vm = _metricsVm(
          FakeProgressMetricsRepository(),
          photos: FakeProgressPhotosRepository(
            uploadError: const ProgressPhotoValidationException('Formato raro'),
          ),
        );
        vm.selectPendingPhoto(_photo('a.jpg'), label: 'a.jpg');
        await vm.submitCheckIn(_draft);
        expect(vm.checkInFeedbackTone, ProgressFeedbackTone.warning);
        vm.dispose();
      },
    );

    test('un error al crear marca el feedback como error', () async {
      final vm = _metricsVm(
        FakeProgressMetricsRepository(
          createError: const ProgressMetricValidationException('Peso inválido'),
        ),
      );
      await vm.submitCheckIn(_draft);
      expect(vm.checkInFeedbackTone, ProgressFeedbackTone.error);
      vm.dispose();
    });

    test('sin repositorio de métricas el feedback es aviso', () async {
      final vm = ProgressViewModel(photos: FakeProgressPhotosRepository());
      await vm.submitCheckIn(_draft);
      expect(vm.checkInFeedbackTone, ProgressFeedbackTone.warning);
      vm.dispose();
    });
  });
}
