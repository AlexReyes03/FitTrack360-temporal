-- CreateTable
CREATE TABLE "PendingIdentityDeletion" (
    "firebaseUid" TEXT NOT NULL,
    "attempts" INTEGER NOT NULL DEFAULT 0,
    "lastError" TEXT,
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,

    CONSTRAINT "PendingIdentityDeletion_pkey" PRIMARY KEY ("firebaseUid")
);

