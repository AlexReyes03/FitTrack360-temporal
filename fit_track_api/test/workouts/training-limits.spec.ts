import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import {
  BODY_METRIC_LIMITS,
  ROUTINE_LIMITS,
  WORKOUT_LIMITS,
} from '../../src/common/validation/training-limits';
import { CreateBodyMetricDto } from '../../src/progress/dto/create-body-metric.dto';
import { UpdateBodyMetricDto } from '../../src/progress/dto/update-body-metric.dto';
import {
  CreateRoutineDto,
  UpdateRoutineDto,
} from '../../src/routines/dto/routine.dto';
import {
  roundVolume,
  sessionVolume,
  setVolume,
} from '../../src/workouts/domain/workout-metrics';
import { CreateWorkoutSetDto } from '../../src/workouts/dto/create-workout-set.dto';
import { CreateWorkoutDto } from '../../src/workouts/dto/create-workout.dto';
import { UpdateWorkoutDto } from '../../src/workouts/dto/update-workout.dto';

// AUD-08 (#268): cotas máximas de series, sesiones, rutinas y métricas.

const baseSet = { exerciseId: '0001', order: 1, weight: 80, reps: 10 };
const baseWorkout = { startedAt: '2026-11-04T10:00:00.000Z' };
const baseEntry = {
  exerciseId: '0001',
  position: 1,
  targetSets: 3,
  targetReps: 10,
};

async function errorsOf<T extends object>(
  cls: new () => T,
  plain: Record<string, unknown>,
): Promise<string[]> {
  const errors = await validate(plainToInstance(cls, plain));
  const props: string[] = [];
  const walk = (list: typeof errors, prefix: string) => {
    for (const error of list) {
      const path = prefix ? `${prefix}.${error.property}` : error.property;
      if (error.constraints) props.push(path);
      if (error.children?.length) walk(error.children, path);
    }
  };
  walk(errors, '');
  return props;
}

function sets(count: number) {
  return Array.from({ length: count }, (_, index) => ({
    ...baseSet,
    order: index + 1,
  }));
}

describe('Cotas de entrenamientos (AUD-08)', () => {
  it('fija valores coherentes entre rutinas y sesiones', () => {
    expect(WORKOUT_LIMITS.maxWeightKg).toBe(1000);
    expect(WORKOUT_LIMITS.maxReps).toBe(1000);
    expect(WORKOUT_LIMITS.maxNotesLength).toBe(1000);
    expect(WORKOUT_LIMITS.maxLocationLength).toBe(120);
    // Iniciar la rutina más grande debe caber en una sesión.
    expect(WORKOUT_LIMITS.maxSets).toBe(
      ROUTINE_LIMITS.maxExercises * ROUTINE_LIMITS.maxTargetSets,
    );
    expect(WORKOUT_LIMITS.maxSets).toBe(10_000);
    expect(ROUTINE_LIMITS.maxTargetReps).toBe(WORKOUT_LIMITS.maxReps);
    expect(BODY_METRIC_LIMITS.maxWeightKg).toBe(500);
    expect(BODY_METRIC_LIMITS.maxWaistCm).toBe(300);
  });

  describe('CreateWorkoutSetDto', () => {
    it('acepta los valores en el límite', async () => {
      expect(
        await errorsOf(CreateWorkoutSetDto, {
          ...baseSet,
          order: 10_000,
          weight: 1000,
          reps: 1000,
        }),
      ).toEqual([]);
    });

    it.each([
      ['weight', { weight: 1000.01 }],
      ['weight', { weight: 1e308 }],
      ['reps', { reps: 1001 }],
      ['reps', { reps: 2_147_483_648 }],
      ['order', { order: 10_001 }],
      ['order', { order: 2_147_483_648 }],
      ['exerciseId', { exerciseId: 'x'.repeat(65) }],
    ])('rechaza %s fuera de rango (%j)', async (field, patch) => {
      expect(
        await errorsOf(CreateWorkoutSetDto, { ...baseSet, ...patch }),
      ).toContain(field);
    });

    it('rechaza NaN e Infinity en el peso', async () => {
      for (const weight of [Number.NaN, Number.POSITIVE_INFINITY]) {
        expect(
          await errorsOf(CreateWorkoutSetDto, { ...baseSet, weight }),
        ).toContain('weight');
      }
    });
  });

  describe.each([
    ['CreateWorkoutDto', CreateWorkoutDto, baseWorkout],
    ['UpdateWorkoutDto', UpdateWorkoutDto, {}],
  ] as const)('%s', (_name, cls, base) => {
    it('acepta notas, ubicación y número de series en el límite', async () => {
      expect(
        await errorsOf(cls as new () => object, {
          ...base,
          notes: 'n'.repeat(1000),
          location: 'l'.repeat(120),
          sets: sets(10_000),
        }),
      ).toEqual([]);
    });

    it('rechaza notas de más de 1000 caracteres', async () => {
      expect(
        await errorsOf(cls as new () => object, {
          ...base,
          notes: 'n'.repeat(1001),
        }),
      ).toContain('notes');
    });

    it('rechaza ubicación de más de 120 caracteres', async () => {
      expect(
        await errorsOf(cls as new () => object, {
          ...base,
          location: 'l'.repeat(121),
        }),
      ).toContain('location');
    });

    it('rechaza más de 10 000 series', async () => {
      expect(
        await errorsOf(cls as new () => object, {
          ...base,
          sets: sets(10_001),
        }),
      ).toContain('sets');
    });

    it('valida las cotas de cada serie anidada', async () => {
      expect(
        await errorsOf(cls as new () => object, {
          ...base,
          sets: [{ ...baseSet, reps: 2_147_483_648 }],
        }),
      ).toContain('sets.0.reps');
    });
  });

  it('CreateWorkoutDto rechaza un routineId demasiado largo', async () => {
    expect(
      await errorsOf(CreateWorkoutDto, {
        ...baseWorkout,
        routineId: 'r'.repeat(65),
      }),
    ).toContain('routineId');
  });

  describe('Rutinas', () => {
    it('acepta la rutina más grande permitida', async () => {
      const exercises = Array.from({ length: 100 }, (_, index) => ({
        ...baseEntry,
        position: index + 1,
        targetSets: 100,
        targetReps: 1000,
      }));
      expect(
        await errorsOf(CreateRoutineDto, { name: 'R'.repeat(120), exercises }),
      ).toEqual([]);
    });

    it('acepta la posición máxima exacta (1000)', async () => {
      for (const cls of [CreateRoutineDto, UpdateRoutineDto]) {
        expect(
          await errorsOf(cls, {
            name: 'A',
            exercises: [{ ...baseEntry, position: 1000 }],
          }),
        ).toEqual([]);
      }
    });

    it('rechaza un nombre de 121 caracteres', async () => {
      for (const cls of [CreateRoutineDto, UpdateRoutineDto]) {
        expect(
          await errorsOf(cls, {
            name: 'R'.repeat(121),
            exercises: [baseEntry],
          }),
        ).toContain('name');
      }
    });

    it('rechaza más de 100 ejercicios', async () => {
      const exercises = Array.from({ length: 101 }, (_, index) => ({
        ...baseEntry,
        position: index + 1,
      }));
      for (const cls of [CreateRoutineDto, UpdateRoutineDto]) {
        expect(
          await errorsOf(cls, {
            name: 'A',
            exercises,
          }),
        ).toContain('exercises');
      }
    });

    it.each([
      ['exercises.0.position', { position: 1001 }],
      ['exercises.0.position', { position: 2_147_483_648 }],
      ['exercises.0.targetSets', { targetSets: 101 }],
      ['exercises.0.targetReps', { targetReps: 1001 }],
      ['exercises.0.exerciseId', { exerciseId: 'x'.repeat(65) }],
    ])('rechaza %s fuera de rango (%j)', async (field, patch) => {
      for (const cls of [CreateRoutineDto, UpdateRoutineDto]) {
        expect(
          await errorsOf(cls, {
            name: 'A',
            exercises: [{ ...baseEntry, ...patch }],
          }),
        ).toContain(field);
      }
    });
  });

  describe('Métricas corporales', () => {
    const measuredAt = '2026-11-10T07:30:00.000Z';

    it('acepta peso y cintura en el límite', async () => {
      expect(
        await errorsOf(CreateBodyMetricDto, {
          measuredAt,
          weightKg: 500,
          waistCm: 300,
        }),
      ).toEqual([]);
      expect(
        await errorsOf(UpdateBodyMetricDto, { weightKg: 500, waistCm: 300 }),
      ).toEqual([]);
    });

    it('acepta bodyFatPercent en el límite', async () => {
      expect(
        await errorsOf(CreateBodyMetricDto, {
          measuredAt,
          weightKg: 72,
          bodyFatPercent: BODY_METRIC_LIMITS.maxBodyFatPercent,
        }),
      ).toEqual([]);
      expect(
        await errorsOf(UpdateBodyMetricDto, {
          bodyFatPercent: BODY_METRIC_LIMITS.maxBodyFatPercent,
        }),
      ).toEqual([]);
    });

    it('rechaza bodyFatPercent por encima del límite', async () => {
      expect(
        await errorsOf(CreateBodyMetricDto, {
          measuredAt,
          weightKg: 72,
          bodyFatPercent: BODY_METRIC_LIMITS.maxBodyFatPercent + 0.1,
        }),
      ).toContain('bodyFatPercent');
      expect(
        await errorsOf(UpdateBodyMetricDto, {
          bodyFatPercent: BODY_METRIC_LIMITS.maxBodyFatPercent + 0.1,
        }),
      ).toContain('bodyFatPercent');
    });

    it('rechaza peso y cintura por encima del límite', async () => {
      expect(
        await errorsOf(CreateBodyMetricDto, {
          measuredAt,
          weightKg: 500.01,
          waistCm: 300.1,
        }),
      ).toEqual(expect.arrayContaining(['weightKg', 'waistCm']));
      expect(
        await errorsOf(UpdateBodyMetricDto, { weightKg: 1e308, waistCm: 1e9 }),
      ).toEqual(expect.arrayContaining(['weightKg', 'waistCm']));
    });
  });

  describe('Volumen', () => {
    it('es finito con la sesión más grande permitida', () => {
      const max = Array.from({ length: WORKOUT_LIMITS.maxSets }, () => ({
        weight: WORKOUT_LIMITS.maxWeightKg,
        reps: WORKOUT_LIMITS.maxReps,
      }));
      expect(setVolume(1000, 1000)).toBe(1_000_000);
      expect(sessionVolume(max)).toBe(10_000_000_000);
      expect(Number.isFinite(sessionVolume(max))).toBe(true);
    });

    it('nunca devuelve Infinity ni NaN con datos previos a las cotas', () => {
      for (const value of [
        roundVolume(Number.POSITIVE_INFINITY),
        roundVolume(Number.NEGATIVE_INFINITY),
        roundVolume(Number.NaN),
        setVolume(1e308, 1000),
        sessionVolume([
          { weight: 1e308, reps: 1000 },
          { weight: 1e308, reps: 1000 },
        ]),
      ]) {
        expect(Number.isFinite(value)).toBe(true);
        expect(JSON.parse(JSON.stringify({ value })).value).not.toBeNull();
      }
      expect(roundVolume(Number.NaN)).toBe(0);
      expect(roundVolume(12.345)).toBe(12.35);
    });
  });
});
