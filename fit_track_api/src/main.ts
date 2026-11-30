import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';
import { APP_HTTP_OPTIONS, configureApp } from './app.setup';
import { validateEnv } from './config/env';
import { resolveApiPort } from './config/port';

async function bootstrap(): Promise<void> {
  validateEnv(process.env);
  const port = resolveApiPort(process.env.PORT);
  const app = await NestFactory.create(AppModule, APP_HTTP_OPTIONS);
  configureApp(app);
  await app.listen(port);
}

void bootstrap();
