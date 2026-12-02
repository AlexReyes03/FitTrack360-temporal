import {
  resolveDay,
  UTC_OFFSET_MAX,
  UTC_OFFSET_MIN,
} from '../../dashboard/domain/day-summary';

/** Categorías de recordatorio diario. */
export type ReminderCategory = 'workout' | 'meals' | 'biometrics';

/** Día local del usuario como rango UTC semiabierto `[start, end)`. */
export interface ReminderDay {
  /** Fecha local `YYYY-MM-DD`. */
  date: string;
  start: Date;
  end: Date;
}

function isValidOffset(value: number | null | undefined): value is number {
  return (
    typeof value === 'number' &&
    Number.isInteger(value) &&
    value >= UTC_OFFSET_MIN &&
    value <= UTC_OFFSET_MAX
  );
}

/**
 * Día local del usuario en `referenceDate` (A-13, AUD-10). Usa la misma
 * función que el dashboard (`resolveDay`) para que "hoy" signifique lo mismo
 * en Inicio y en los recordatorios. Sin desfase guardado (o fuera de rango)
 * se usa UTC, como antes.
 */
export function reminderDay(
  referenceDate: Date,
  utcOffsetMinutes: number | null | undefined,
): ReminderDay {
  const offset = isValidOffset(utcOffsetMinutes) ? utcOffsetMinutes : 0;
  return resolveDay(undefined, offset, referenceDate);
}

/** Clave única del recordatorio: `<categoría>:<día local>`. */
export function reminderDedupeKey(
  category: ReminderCategory,
  localDate: string,
): string {
  return `${category}:${localDate}`;
}
