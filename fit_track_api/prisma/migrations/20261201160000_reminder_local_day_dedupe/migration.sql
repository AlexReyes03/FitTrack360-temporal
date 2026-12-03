-- AUD-10 (A-13): los recordatorios usan el día local del usuario y se
-- deduplican con una restricción única en lugar de "consultar y crear".

-- AlterTable: desfase UTC del dispositivo en minutos (null = sin reportar).
ALTER TABLE "UserSettings" ADD COLUMN "utcOffsetMinutes" INTEGER;

-- AlterTable: clave de deduplicación por usuario y tipo.
ALTER TABLE "Notification" ADD COLUMN "dedupeKey" TEXT;

-- Backfill: los recordatorios ya enviados guardan la clave en metadata. Solo
-- se copia a una fila por (usuario, tipo, clave) para que el índice único se
-- pueda crear aunque existan duplicados previos de la carrera.
UPDATE "Notification" AS n
SET "dedupeKey" = n."metadata"->>'dedupeKey'
FROM (
  SELECT DISTINCT ON ("userId", "type", "metadata"->>'dedupeKey') "id"
  FROM "Notification"
  WHERE "type" = 'REMINDER' AND "metadata"->>'dedupeKey' IS NOT NULL
  ORDER BY "userId", "type", "metadata"->>'dedupeKey', "createdAt", "id"
) AS firsts
WHERE n."id" = firsts."id";

-- CreateIndex
CREATE UNIQUE INDEX "Notification_userId_type_dedupeKey_key" ON "Notification"("userId", "type", "dedupeKey");
