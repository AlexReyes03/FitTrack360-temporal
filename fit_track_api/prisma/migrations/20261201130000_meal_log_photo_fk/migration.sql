-- AUD-06: MealLog.photoId pasa a ser llave foránea hacia Photo.id.
-- Antes de crear la FK se limpian los valores que ya no son válidos: ids de
-- fotos que no existen (borradas o inventadas) y fotos de otro usuario. Así la
-- migración no falla con datos reales y no quedan comidas apuntando a fotos
-- ajenas.
UPDATE "MealLog" SET "photoId" = NULL
WHERE "photoId" IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM "Photo"
    WHERE "Photo"."id" = "MealLog"."photoId"
      AND "Photo"."userId" = "MealLog"."userId"
  );

-- CreateIndex
CREATE INDEX "MealLog_photoId_idx" ON "MealLog"("photoId");

-- AddForeignKey
ALTER TABLE "MealLog" ADD CONSTRAINT "MealLog_photoId_fkey" FOREIGN KEY ("photoId") REFERENCES "Photo"("id") ON DELETE SET NULL ON UPDATE CASCADE;
