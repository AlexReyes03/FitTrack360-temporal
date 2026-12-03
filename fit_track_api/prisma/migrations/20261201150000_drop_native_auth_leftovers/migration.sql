-- AUD-15: elimina los restos de la autenticación nativa (Argon2 + JWT propio).
-- Desde AUTH-01 (20261116030000_firebase_auth_uid) Firebase Auth guarda las
-- contraseñas, emite y renueva los tokens y envía el correo de recuperación.
-- Nada lee ni escribe estas tablas ni la columna: los refresh tokens y códigos
-- de recuperación solo guardaban hashes ya inservibles y passwordHash quedó
-- nullable y sin uso. No hay datos que conservar.

-- DropForeignKey
ALTER TABLE "PasswordResetCode" DROP CONSTRAINT "PasswordResetCode_userId_fkey";

-- DropForeignKey
ALTER TABLE "RefreshToken" DROP CONSTRAINT "RefreshToken_userId_fkey";

-- AlterTable
ALTER TABLE "User" DROP COLUMN "passwordHash";

-- DropTable
DROP TABLE "PasswordResetCode";

-- DropTable
DROP TABLE "RefreshToken";
