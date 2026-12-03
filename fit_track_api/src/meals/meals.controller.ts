import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UnauthorizedException,
  UseGuards,
} from '@nestjs/common';
import {
  ApiBadRequestResponse,
  ApiBearerAuth,
  ApiCreatedResponse,
  ApiNoContentResponse,
  ApiNotFoundResponse,
  ApiOkResponse,
  ApiOperation,
  ApiParam,
  ApiTags,
  ApiUnauthorizedResponse,
} from '@nestjs/swagger';
import {
  JwtAuthGuard,
  type AuthenticatedRequest,
} from '../auth/jwt-auth.guard';
import { CreateMealDto } from './dto/create-meal.dto';
import {
  DailyNutritionSummaryDto,
  DailySummaryQueryDto,
} from './dto/daily-nutrition-summary.dto';
import { MealPageResponseDto } from './dto/meal-page-response.dto';
import { MealQueryDto } from './dto/meal-query.dto';
import { UpdateMealDto } from './dto/update-meal.dto';
import { MealResponseDto } from './dto/meal-response.dto';
import { MealsService } from './meals.service';

@ApiTags('meals')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('meals')
export class MealsController {
  constructor(private readonly mealsService: MealsService) {}

  @Post()
  @ApiOperation({
    summary:
      'Crea un nuevo registro de comida con alimentos anidados y macros congelados',
  })
  @ApiCreatedResponse({
    description:
      'Comida registrada exitosamente con sus alimentos y totales calculados',
    type: MealResponseDto,
  })
  @ApiBadRequestResponse({
    description:
      'Datos inválidos, mealType incorrecto o macros negativos (400)',
  })
  @ApiUnauthorizedResponse({
    description: 'Token no proporcionado o inválido (401)',
  })
  create(
    @Req() req: AuthenticatedRequest,
    @Body() createMealDto: CreateMealDto,
  ): Promise<MealResponseDto> {
    const userId = this.getUserId(req);
    return this.mealsService.create(userId, createMealDto);
  }

  @Get()
  @ApiOperation({
    summary:
      'Comidas paginadas del usuario autenticado (eatenAt desc, id desc), con rango opcional',
  })
  @ApiOkResponse({
    description:
      'Página de comidas. total cuenta todas las comidas del filtro, no solo esta página',
    type: MealPageResponseDto,
  })
  @ApiBadRequestResponse({
    description:
      'page < 1, pageSize fuera de 1..100, fechas inválidas o from posterior a to (400)',
  })
  @ApiUnauthorizedResponse({
    description: 'Token no proporcionado o inválido (401)',
  })
  findAll(
    @Req() req: AuthenticatedRequest,
    @Query() query: MealQueryDto,
  ): Promise<MealPageResponseDto> {
    const userId = this.getUserId(req);
    return this.mealsService.findAll(userId, query);
  }

  @Get('summary')
  @ApiOperation({
    summary:
      'Obtiene el resumen diario o por rango de fechas de calorías y macronutrientes desglosado por tipo de comida',
  })
  @ApiOkResponse({
    description: 'Resumen nutricional del usuario autenticado',
    type: DailyNutritionSummaryDto,
  })
  @ApiBadRequestResponse({
    description:
      'Parámetros de fecha inválidos, from posterior a to o rango mayor a 366 días (400)',
  })
  @ApiUnauthorizedResponse({
    description: 'Token no proporcionado o inválido (401)',
  })
  getDailySummary(
    @Req() req: AuthenticatedRequest,
    @Query() query: DailySummaryQueryDto,
  ): Promise<DailyNutritionSummaryDto> {
    const userId = this.getUserId(req);
    return this.mealsService.getDailySummary(userId, query);
  }

  @Get(':id')
  @ApiOperation({
    summary: 'Obtiene el detalle de un registro de comida por ID',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID del registro de comida',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiOkResponse({
    description: 'Registro de comida encontrado',
    type: MealResponseDto,
  })
  @ApiNotFoundResponse({
    description:
      'Comida no encontrada o no pertenece al usuario autenticado (Regla S4: 404)',
  })
  @ApiUnauthorizedResponse({
    description: 'Token no proporcionado o inválido (401)',
  })
  findOne(
    @Req() req: AuthenticatedRequest,
    @Param('id') id: string,
  ): Promise<MealResponseDto> {
    const userId = this.getUserId(req);
    return this.mealsService.findOne(userId, id);
  }

  @Patch(':id')
  @ApiOperation({
    summary:
      'Actualiza un registro de comida perteneciente al usuario autenticado',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID del registro de comida',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiOkResponse({
    description: 'Comida actualizada exitosamente',
    type: MealResponseDto,
  })
  @ApiBadRequestResponse({
    description: 'Datos inválidos o mealType incorrecto (400)',
  })
  @ApiNotFoundResponse({
    description:
      'Comida no encontrada o no pertenece al usuario autenticado (Regla S4: 404)',
  })
  @ApiUnauthorizedResponse({
    description: 'Token no proporcionado o inválido (401)',
  })
  update(
    @Req() req: AuthenticatedRequest,
    @Param('id') id: string,
    @Body() updateMealDto: UpdateMealDto,
  ): Promise<MealResponseDto> {
    const userId = this.getUserId(req);
    return this.mealsService.update(userId, id, updateMealDto);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  @ApiOperation({
    summary:
      'Elimina un registro de comida perteneciente al usuario autenticado',
  })
  @ApiParam({
    name: 'id',
    description: 'Identificador UUID del registro de comida',
    example: '3fa85f64-5717-4562-b3fc-2c963f66afa6',
  })
  @ApiNoContentResponse({ description: 'Comida eliminada exitosamente' })
  @ApiNotFoundResponse({
    description:
      'Comida no encontrada o no pertenece al usuario autenticado (Regla S4: 404)',
  })
  @ApiUnauthorizedResponse({
    description: 'Token no proporcionado o inválido (401)',
  })
  async remove(
    @Req() req: AuthenticatedRequest,
    @Param('id') id: string,
  ): Promise<void> {
    const userId = this.getUserId(req);
    await this.mealsService.remove(userId, id);
  }

  private getUserId(req: AuthenticatedRequest): string {
    const userId = req.user?.sub;
    if (!userId) {
      throw new UnauthorizedException('Token requerido');
    }
    return userId;
  }
}
