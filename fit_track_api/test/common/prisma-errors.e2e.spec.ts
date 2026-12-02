import { jest } from '@jest/globals';
import {
  Controller,
  Delete,
  HttpCode,
  Injectable,
  INestApplication,
  Logger,
  Param,
} from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { Prisma } from '@prisma/client';
import request from 'supertest';
import { App } from 'supertest/types';
import { APP_HTTP_OPTIONS, configureApp } from '../../src/app.setup';

/**
 * Delegado de Prisma simulado: borra una vez y, como Postgres, la segunda vez
 * lanza el error real `P2025` del cliente de Prisma.
 */
class FakeRoutineDelegate {
  private readonly rows = new Set(['r-1']);

  delete(args: { where: { id: string } }): Promise<{ id: string }> {
    if (!this.rows.delete(args.where.id)) {
      return Promise.reject(
        new Prisma.PrismaClientKnownRequestError(
          'An operation failed because it depends on one or more records that were required but not found. No record was found for a delete.',
          {
            code: 'P2025',
            clientVersion: '6.19.3',
            meta: { modelName: 'Routine', cause: 'No record was found' },
          },
        ),
      );
    }
    return Promise.resolve({ id: args.where.id });
  }
}

@Injectable()
class RoutineStore {
  readonly routine = new FakeRoutineDelegate();
}

@Controller('aud12-routines')
class Aud12Controller {
  constructor(private readonly store: RoutineStore) {}

  @Delete(':id')
  @HttpCode(204)
  async remove(@Param('id') id: string): Promise<void> {
    await this.store.routine.delete({ where: { id } });
  }
}

describe('Errores de Prisma en una petición real (AUD-12 #272)', () => {
  let app: INestApplication<App>;
  let logError: jest.SpiedFunction<Logger['error']>;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      controllers: [Aud12Controller],
      providers: [RoutineStore],
    }).compile();
    app =
      moduleRef.createNestApplication<INestApplication<App>>(APP_HTTP_OPTIONS);
    configureApp(app);
    await app.init();
  });

  beforeEach(() => {
    logError = jest
      .spyOn(Logger.prototype, 'error')
      .mockImplementation(() => undefined);
  });

  afterEach(() => {
    logError.mockRestore();
  });

  afterAll(async () => {
    await app.close();
  });

  it('borrar dos veces el mismo registro: la segunda responde 404, no 500', async () => {
    await request(app.getHttpServer())
      .delete('/api/v1/aud12-routines/r-1')
      .expect(204);

    const second = await request(app.getHttpServer())
      .delete('/api/v1/aud12-routines/r-1')
      .set('x-request-id', 'aud12-doble-borrado')
      .expect(404);

    expect(second.body).toEqual({
      code: 'NOT_FOUND',
      message: 'Recurso no encontrado',
      requestId: 'aud12-doble-borrado',
    });
    expect(JSON.stringify(second.body)).not.toMatch(/Routine|P2025|record/i);
    expect(logError).not.toHaveBeenCalled();
  });
});
