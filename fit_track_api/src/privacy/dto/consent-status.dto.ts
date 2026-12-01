import { ApiProperty } from '@nestjs/swagger';

/** Respuesta de GET /users/me/privacy-consent. */
export class ConsentStatusResponseDto {
  @ApiProperty({
    example: '2',
    description: 'Versión del aviso que aceptó el usuario',
  })
  privacyNoticeVersion!: string;

  @ApiProperty({
    type: String,
    format: 'date-time',
    description: 'Momento en que se registró el consentimiento',
  })
  privacyConsentAt!: Date;

  @ApiProperty({ example: '2', description: 'Versión vigente del aviso' })
  currentVersion!: string;

  @ApiProperty({
    description: 'true si la versión aceptada es la vigente',
  })
  upToDate!: boolean;
}
