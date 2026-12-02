/**
 * Subconjunto de la semántica de Prisma para dobles en memoria (AUD-07):
 * `where` con igualdad, `{ gte, gt, lte, lt }` y `OR`; `orderBy` como objeto o
 * arreglo; `skip`/`take`. Suficiente para probar paginación y rangos sin base.
 */
type Comparable = Date | number | string;
type Condition =
  | Comparable
  | null
  | { gte?: Comparable; gt?: Comparable; lte?: Comparable; lt?: Comparable };

export interface InMemoryWhere {
  OR?: InMemoryWhere[];
  [field: string]: Condition | InMemoryWhere[] | undefined;
}

export type InMemoryOrderBy =
  Record<string, 'asc' | 'desc'> | Array<Record<string, 'asc' | 'desc'>>;

export interface InMemoryFindManyArgs {
  where?: InMemoryWhere;
  orderBy?: InMemoryOrderBy;
  skip?: number;
  take?: number;
}

function value(raw: unknown): number | string | null {
  if (raw instanceof Date) return raw.getTime();
  if (typeof raw === 'number' || typeof raw === 'string') return raw;
  return null;
}

function matchesCondition(actual: unknown, condition: Condition): boolean {
  if (condition === null) return actual === null;
  if (
    condition instanceof Date ||
    typeof condition === 'number' ||
    typeof condition === 'string'
  ) {
    return value(actual) === value(condition);
  }
  const current = value(actual);
  if (current === null) return false;
  const bound = (raw: Comparable | undefined) =>
    raw === undefined ? undefined : value(raw)!;
  const gte = bound(condition.gte);
  const gt = bound(condition.gt);
  const lte = bound(condition.lte);
  const lt = bound(condition.lt);
  if (gte !== undefined && current < gte) return false;
  if (gt !== undefined && current <= gt) return false;
  if (lte !== undefined && current > lte) return false;
  if (lt !== undefined && current >= lt) return false;
  return true;
}

export function matchesWhere(row: object, where?: InMemoryWhere): boolean {
  if (!where) return true;
  const record = row as Record<string, unknown>;
  for (const [field, condition] of Object.entries(where)) {
    if (condition === undefined) continue;
    if (field === 'OR') {
      const branches = condition as InMemoryWhere[];
      if (!branches.some((branch) => matchesWhere(row, branch))) return false;
      continue;
    }
    if (!matchesCondition(record[field], condition as Condition)) return false;
  }
  return true;
}

export function sortRows<T extends object>(
  rows: T[],
  orderBy?: InMemoryOrderBy,
): T[] {
  if (!orderBy) return [...rows];
  const keys = Array.isArray(orderBy) ? orderBy : [orderBy];
  return [...rows].sort((a, b) => {
    for (const key of keys) {
      const [field, direction] = Object.entries(key)[0]!;
      const left = value((a as Record<string, unknown>)[field]);
      const right = value((b as Record<string, unknown>)[field]);
      if (left === right || left === null || right === null) continue;
      const delta = left < right ? -1 : 1;
      return direction === 'desc' ? -delta : delta;
    }
    return 0;
  });
}

export function findManyInMemory<T extends object>(
  rows: T[],
  args: InMemoryFindManyArgs = {},
): T[] {
  const filtered = rows.filter((row) => matchesWhere(row, args.where));
  const sorted = sortRows(filtered, args.orderBy);
  const skip = args.skip ?? 0;
  return args.take === undefined
    ? sorted.slice(skip)
    : sorted.slice(skip, skip + args.take);
}

export function countInMemory<T extends object>(
  rows: T[],
  args: { where?: InMemoryWhere } = {},
): number {
  return rows.filter((row) => matchesWhere(row, args.where)).length;
}
