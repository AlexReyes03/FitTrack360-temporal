import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { AppController } from './app.controller';
import { AppService } from './app.service';
import { AuthModule } from './auth/auth.module';
import {
  RATE_LIMIT_APP_GUARD,
  RateLimitModule,
} from './common/rate-limit/rate-limit.module';
import { validateEnv } from './config/env';
import { DashboardModule } from './dashboard/dashboard.module';
import { FoodsModule } from './foods/foods.module';
import { HealthModule } from './health/health.module';
import { MealsModule } from './meals/meals.module';
import { NotificationsModule } from './notifications/notifications.module';
import { PrismaModule } from './prisma/prisma.module';
import { PrivacyModule } from './privacy/privacy.module';
import { PhotosModule } from './photos/photos.module';
import { ProgressModule } from './progress/progress.module';
import { RoutinesModule } from './routines/routines.module';
import { ExercisesModule } from './exercises/exercises.module';
import { ExerciseMediaModule } from './static/exercise-media.module';
import { StorageModule } from './storage/storage.module';
import { UsersModule } from './users/users.module';
import { WorkoutsModule } from './workouts/workouts.module';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true, validate: validateEnv }),
    PrismaModule,
    RateLimitModule,
    HealthModule,
    AuthModule,
    UsersModule,
    StorageModule,
    PhotosModule,
    PrivacyModule,
    WorkoutsModule,
    RoutinesModule,
    FoodsModule,
    MealsModule,
    NotificationsModule,
    ExercisesModule,
    DashboardModule,
    ProgressModule,
    ExerciseMediaModule.register(),
  ],
  controllers: [AppController],
  providers: [AppService, RATE_LIMIT_APP_GUARD],
})
export class AppModule {}
