import { ApiProperty } from '@nestjs/swagger';

/** Cuerpo del 202 de la cancelación cuando la identidad sigue pendiente (QA-06). */
export class AccountDeletionPendingDto {
  @ApiProperty({
    enum: ['pending'],
    description:
      'Los datos ya se eliminaron; la identidad de Firebase se reintentará en el siguiente inicio de sesión',
  })
  identityDeletion!: 'pending';
}
