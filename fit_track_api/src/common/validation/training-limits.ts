/**
 * Cotas máximas de los datos de entrenamiento y métricas corporales
 * (AUD-08, decisión A-10 en docs/specs/04-arquitectura.md).
 *
 * Una sola fuente para los DTO: un valor fuera de rango responde 400 en la
 * validación y nunca llega a Postgres (INT de 32 bits) ni produce un volumen
 * `Infinity`. La app Flutter usa los mismos máximos en sus formularios.
 */

/** Rutinas: plantillas que al iniciarse generan las series de una sesión. */
export const ROUTINE_LIMITS = {
  maxNameLength: 120,
  maxExercises: 100,
  /** Posición del ejercicio; admite huecos (10, 20, 30…). */
  maxPosition: 1000,
  maxTargetSets: 100,
  maxTargetReps: 1000,
} as const;

/** Sesiones de entrenamiento y sus series. */
export const WORKOUT_LIMITS = {
  /** Peso por serie en kg; supera cualquier marca humana (prensa incluida). */
  maxWeightKg: 1000,
  maxReps: ROUTINE_LIMITS.maxTargetReps,
  /**
   * Series por sesión: lo que genera iniciar la rutina más grande
   * (ejercicios × series objetivo). El `order` de una serie no lo supera.
   */
  maxSets: ROUTINE_LIMITS.maxExercises * ROUTINE_LIMITS.maxTargetSets,
  maxNotesLength: 1000,
  maxLocationLength: 120,
} as const;

/** Identificadores de catálogo o de rutina (UUID u «0001»). */
export const MAX_ID_LENGTH = 64;

/** Métricas corporales (Progreso). */
export const BODY_METRIC_LIMITS = {
  /** Mismo máximo que el formulario de la app (`BodyWeightLimits.maxKg`). */
  maxWeightKg: 500,
  maxBodyFatPercent: 100,
  maxWaistCm: 300,
} as const;
