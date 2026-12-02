import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import type { WorkoutSessionSnapshot } from './domain/workout-metrics';
import { CreateWorkoutSetDto } from './dto/create-workout-set.dto';
import { CreateWorkoutDto } from './dto/create-workout.dto';
import {
  resolveListRange,
  resolvePage,
} from '../common/pagination/page-query.dto';
import { UpdateWorkoutDto } from './dto/update-workout.dto';
import { WorkoutPageResponseDto } from './dto/workout-page-response.dto';
import { WorkoutQueryDto } from './dto/workout-query.dto';
import { WorkoutResponseDto } from './dto/workout-response.dto';

export interface NormalizedWorkoutSetInput {
  exerciseId: string;
  order: number;
  weight: number;
  reps: number;
  rpe: number | null;
  rir: number | null;
}

interface ExerciseRef {
  id: string;
  name: string;
}

interface StoredSet extends NormalizedWorkoutSetInput {
  id: string;
  sessionId: string;
  createdAt: Date;
  updatedAt: Date;
  exercise?: ExerciseRef | null;
}

interface StoredSession {
  id: string;
  userId: string;
  startedAt: Date;
  endedAt: Date | null;
  location: string | null;
  notes: string | null;
  routineId?: string | null;
  createdAt: Date;
  updatedAt: Date;
  sets?: StoredSet[];
}

// Se consultan como máximo las 1000 sesiones previas para calcular métricas.
const HISTORY_LIMIT = 1000;

// Único orden total del historial: `startedAt desc, id desc`. Lo usan la
// página, el cursor (`to` + `toId`) y el cálculo de la sesión anterior, para
// que un empate de `startedAt` no cambie de resultado entre consultas.
const PAGE_ORDER: Array<{ startedAt: 'desc' } | { id: 'desc' }> = [
  { startedAt: 'desc' },
  { id: 'desc' },
];

type WorkoutWhere = {
  userId: string;
  startedAt?: { gte?: Date; lte?: Date };
  OR?: Array<{
    startedAt: Date | { lt: Date };
    id?: { lt: string };
  }>;
};

const SETS_INCLUDE = {
  sets: {
    orderBy: { order: 'asc' as const },
    include: { exercise: { select: { id: true, name: true } } },
  },
};

@Injectable()
export class WorkoutsService {
  constructor(private readonly prisma: PrismaService) {}

  async create(
    userId: string,
    dto: CreateWorkoutDto,
  ): Promise<WorkoutResponseDto> {
    if (dto.routineId) {
      const routine = await this.prisma.routine.findFirst({
        where: { id: dto.routineId, userId },
        select: { id: true },
      });
      if (!routine) throw new NotFoundException('Rutina no encontrada');
    }
    const startedAt = new Date(dto.startedAt);
    const endedAt = dto.endedAt ? new Date(dto.endedAt) : null;
    this.assertDateOrder(startedAt, endedAt);
    const sets = await this.prepareSets(dto.sets ?? []);

    const session = await this.sessions().create({
      data: {
        userId,
        routineId: dto.routineId ?? null,
        startedAt,
        endedAt,
        location: normalizeLocation(dto.location),
        notes: dto.notes ?? null,
        sets: sets.length > 0 ? { create: sets } : undefined,
      },
      include: SETS_INCLUDE,
    });

    return this.present(userId, session);
  }

  /**
   * Historial paginado (AUD-07): `page`/`pageSize` como `GET /exercises`,
   * orden `startedAt desc, id desc` y rango opcional sobre `startedAt`.
   */
  async findAll(
    userId: string,
    query: WorkoutQueryDto = {},
  ): Promise<WorkoutPageResponseDto> {
    const { page, pageSize, skip } = resolvePage(query);
    const startedAt = resolveListRange(query.from, query.to);
    const where = this.listWhere(userId, query, startedAt);
    const [rows, total] = await Promise.all([
      this.sessions().findMany({
        where,
        include: SETS_INCLUDE,
        orderBy: PAGE_ORDER,
        skip,
        take: pageSize,
      }),
      this.sessions().count({ where }),
    ]);
    const items = await this.presentPage(userId, rows);
    return { items, total, page, pageSize };
  }

  /**
   * `from`/`to` acotan por fecha; `to` + `toId` forman el cursor exclusivo
   * `(startedAt, id)` con el que el cliente pide la sesión anterior. Mismo
   * orden total que [PAGE_ORDER], sin restar 1 ms al timestamp.
   */
  private listWhere(
    userId: string,
    query: WorkoutQueryDto,
    range: { gte?: Date; lte?: Date } | undefined,
  ): WorkoutWhere {
    if (query.toId === undefined) {
      return range ? { userId, startedAt: range } : { userId };
    }
    if (query.to === undefined) {
      throw new BadRequestException('toId requiere to');
    }
    const to = new Date(query.to);
    return {
      userId,
      ...(range?.gte ? { startedAt: { gte: range.gte } } : {}),
      OR: [
        { startedAt: { lt: to } },
        { startedAt: to, id: { lt: query.toId } },
      ],
    };
  }

  async findOne(userId: string, id: string): Promise<WorkoutResponseDto> {
    const session = await this.sessions().findFirst({
      where: { id, userId },
      include: SETS_INCLUDE,
    });
    if (!session) {
      throw new NotFoundException('Sesión de entrenamiento no encontrada');
    }
    return this.present(userId, session);
  }

  async update(
    userId: string,
    id: string,
    dto: UpdateWorkoutDto,
  ): Promise<WorkoutResponseDto> {
    const existing = await this.sessions().findFirst({
      where: { id, userId },
      include: SETS_INCLUDE,
    });
    if (!existing) {
      throw new NotFoundException('Sesión de entrenamiento no encontrada');
    }

    const startedAt = dto.startedAt
      ? new Date(dto.startedAt)
      : existing.startedAt;
    const endedAt =
      dto.endedAt !== undefined
        ? dto.endedAt
          ? new Date(dto.endedAt)
          : null
        : existing.endedAt;
    this.assertDateOrder(startedAt, endedAt);

    const sets =
      dto.sets !== undefined ? await this.prepareSets(dto.sets) : undefined;

    const updated = await this.sessions().update({
      where: { id },
      data: {
        startedAt: dto.startedAt ? startedAt : undefined,
        endedAt: dto.endedAt !== undefined ? endedAt : undefined,
        location:
          dto.location !== undefined
            ? normalizeLocation(dto.location)
            : undefined,
        notes: dto.notes !== undefined ? dto.notes : undefined,
        sets: sets !== undefined ? { deleteMany: {}, create: sets } : undefined,
      },
      include: SETS_INCLUDE,
    });

    return this.present(userId, updated);
  }

  async remove(userId: string, id: string): Promise<void> {
    const existing = await this.sessions().findFirst({
      where: { id, userId },
    });
    if (!existing) {
      throw new NotFoundException('Sesión de entrenamiento no encontrada');
    }
    await this.sessions().delete({ where: { id } });
  }

  private async present(
    userId: string,
    session: StoredSession,
  ): Promise<WorkoutResponseDto> {
    const history = await this.sessions().findMany({
      where: {
        userId,
        OR: [
          { startedAt: { lt: session.startedAt } },
          { startedAt: session.startedAt, id: { lt: session.id } },
        ],
      },
      include: SETS_INCLUDE,
      orderBy: PAGE_ORDER,
      take: HISTORY_LIMIT,
    });
    return WorkoutResponseDto.fromSnapshot(
      toSnapshot(session),
      history.map(toSnapshot),
    );
  }

  /**
   * Comparación y últimas marcas de una página con una sola consulta: las
   * sesiones anteriores a la más reciente de la página, hasta cubrir
   * [HISTORY_LIMIT] sesiones previas a la más antigua.
   */
  private async presentPage(
    userId: string,
    rows: StoredSession[],
  ): Promise<WorkoutResponseDto[]> {
    if (rows.length === 0) return [];
    const snapshots = rows.map(toSnapshot);
    const newest = snapshots.reduce((best, item) =>
      isLater(item, best) ? item : best,
    );
    const history = (
      await this.sessions().findMany({
        where: {
          userId,
          OR: [
            { startedAt: { lt: newest.startedAt } },
            { startedAt: newest.startedAt, id: { lt: newest.id } },
          ],
        },
        include: SETS_INCLUDE,
        orderBy: PAGE_ORDER,
        take: rows.length + HISTORY_LIMIT,
      })
    ).map(toSnapshot);
    return snapshots.map((snapshot) => {
      const start = history.findIndex((item) => isLater(snapshot, item));
      const previous =
        start < 0 ? [] : history.slice(start, start + HISTORY_LIMIT);
      return WorkoutResponseDto.fromSnapshot(snapshot, previous);
    });
  }

  private async prepareSets(
    sets: CreateWorkoutSetDto[],
  ): Promise<NormalizedWorkoutSetInput[]> {
    if (sets.length === 0) {
      return [];
    }

    const orders = sets.map((set) => set.order);
    if (new Set(orders).size !== orders.length) {
      throw new BadRequestException(
        'El orden de las series debe ser único dentro de la sesión',
      );
    }

    const exerciseIds = [
      ...new Set(sets.map((set) => set.exerciseId.trim()).filter(Boolean)),
    ];
    const exercises = await this.prisma.exercise.findMany({
      where: { id: { in: exerciseIds } },
      select: { id: true },
    });
    if (exercises.length !== exerciseIds.length) {
      throw new BadRequestException('Uno o más ejercicios no existen');
    }

    return sets.map((set) => ({
      exerciseId: set.exerciseId.trim(),
      order: set.order,
      weight: set.weight,
      reps: set.reps,
      rpe: set.rpe ?? null,
      rir: set.rir ?? null,
    }));
  }

  private assertDateOrder(startedAt: Date, endedAt: Date | null): void {
    if (Number.isNaN(startedAt.getTime())) {
      throw new BadRequestException('startedAt debe ser una fecha válida');
    }
    if (endedAt && Number.isNaN(endedAt.getTime())) {
      throw new BadRequestException('endedAt debe ser una fecha válida');
    }
    if (endedAt && endedAt.getTime() < startedAt.getTime()) {
      throw new BadRequestException(
        'endedAt no puede ser anterior a startedAt',
      );
    }
  }

  private sessions(): {
    create(args: {
      data: {
        userId: string;
        startedAt: Date;
        endedAt: Date | null;
        location: string | null;
        notes: string | null;
        routineId?: string | null;
        sets?: { create: NormalizedWorkoutSetInput[] };
      };
      include?: typeof SETS_INCLUDE;
    }): Promise<StoredSession>;
    findMany(args: {
      where: WorkoutWhere;
      include?: typeof SETS_INCLUDE;
      orderBy?:
        | { startedAt: 'asc' | 'desc' }
        | Array<{ startedAt: 'desc' } | { id: 'desc' }>;
      skip?: number;
      take?: number;
    }): Promise<StoredSession[]>;
    count(args: { where: WorkoutWhere }): Promise<number>;
    findFirst(args: {
      where: { id: string; userId: string };
      include?: typeof SETS_INCLUDE;
    }): Promise<StoredSession | null>;
    update(args: {
      where: { id: string };
      data: {
        startedAt?: Date;
        endedAt?: Date | null;
        location?: string | null;
        notes?: string | null;
        sets?: {
          deleteMany: Record<string, never>;
          create: NormalizedWorkoutSetInput[];
        };
      };
      include?: typeof SETS_INCLUDE;
    }): Promise<StoredSession>;
    delete(args: { where: { id: string } }): Promise<StoredSession>;
  } {
    return this.prisma.workoutSession as unknown as ReturnType<
      WorkoutsService['sessions']
    >;
  }
}

export function normalizeLocation(location: string | undefined): string | null {
  if (location === undefined) {
    return null;
  }
  const trimmed = location.trim();
  return trimmed.length > 0 ? trimmed : null;
}

/** true si [a] es posterior a [b] en el orden `(startedAt, id)` desc. */
function isLater(
  a: WorkoutSessionSnapshot,
  b: WorkoutSessionSnapshot,
): boolean {
  const delta = a.startedAt.getTime() - b.startedAt.getTime();
  if (delta !== 0) return delta > 0;
  return a.id > b.id;
}

function toSnapshot(session: StoredSession): WorkoutSessionSnapshot {
  const sets = [...(session.sets ?? [])].sort((a, b) => a.order - b.order);
  return {
    id: session.id,
    userId: session.userId,
    routineId: session.routineId ?? null,
    startedAt: session.startedAt,
    endedAt: session.endedAt,
    location: session.location ?? null,
    notes: session.notes,
    createdAt: session.createdAt,
    updatedAt: session.updatedAt,
    sets: sets.map((set) => ({
      id: set.id,
      sessionId: set.sessionId,
      exerciseId: set.exerciseId,
      exerciseName: set.exercise?.name ?? null,
      order: set.order,
      weight: set.weight,
      reps: set.reps,
      rpe: set.rpe,
      rir: set.rir,
      createdAt: set.createdAt,
      updatedAt: set.updatedAt,
    })),
  };
}
