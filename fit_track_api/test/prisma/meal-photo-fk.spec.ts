import * as fs from 'node:fs';
import * as path from 'node:path';
import { Prisma } from '@prisma/client';

const MIGRATION = '20261201130000_meal_log_photo_fk';

const getField = (modelName: string, fieldName: string) => {
  const model = Prisma.dmmf.datamodel.models.find((m) => m.name === modelName);
  expect(model).toBeDefined();
  const field = model!.fields.find((f) => f.name === fieldName);
  expect(field).toBeDefined();
  return field!;
};

describe('AUD-06 · MealLog.photoId con llave foránea hacia Photo', () => {
  it('relaciona MealLog.photoId con Photo.id y lo deja en null al borrar la foto', () => {
    const photo = getField('MealLog', 'photo');
    expect(photo.type).toBe('Photo');
    expect(photo.isRequired).toBe(false);
    expect(photo.relationFromFields).toEqual(['photoId']);
    expect(photo.relationToFields).toEqual(['id']);
    expect(photo.relationOnDelete).toBe('SetNull');

    expect(getField('Photo', 'coverOfMeals').type).toBe('MealLog');
  });

  it('conserva la relación existente Photo.mealId (SetNull al borrar la comida)', () => {
    const meal = getField('Photo', 'meal');
    expect(meal.relationFromFields).toEqual(['mealId']);
    expect(meal.relationOnDelete).toBe('SetNull');
    expect(getField('MealLog', 'photos').type).toBe('Photo');
  });

  it('la migración limpia los photoId huérfanos antes de crear la FK con ON DELETE SET NULL', () => {
    const sql = fs.readFileSync(
      path.resolve(
        process.cwd(),
        'prisma/migrations',
        MIGRATION,
        'migration.sql',
      ),
      'utf8',
    );

    const cleanup = sql.indexOf('UPDATE "MealLog" SET "photoId" = NULL');
    const fk = sql.indexOf('ADD CONSTRAINT "MealLog_photoId_fkey"');
    expect(cleanup).toBeGreaterThanOrEqual(0);
    expect(fk).toBeGreaterThan(cleanup);
    expect(sql).toMatch(
      /FOREIGN KEY \("photoId"\) REFERENCES "Photo"\("id"\) ON DELETE SET NULL/,
    );
    expect(sql).toContain('CREATE INDEX "MealLog_photoId_idx"');
  });
});
