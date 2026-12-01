import { forwardRef, Module } from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { AuthModule } from '../auth/auth.module';
import { PrismaModule } from '../prisma/prisma.module';
import { DeviceTokensController } from './device-tokens.controller';
import { DeviceTokensService } from './device-tokens.service';
import {
  NOTIFICATION_DISPATCH_HOOK,
  NotificationEventsService,
  type NotificationDispatchHook,
} from './notification-events.service';
import { NotificationRemindersService } from './notification-reminders.service';
import { NotificationsController } from './notifications.controller';
import { NotificationsService } from './notifications.service';
import { NotificationPushService } from './push/notification-push.service';
import { PUSH_MESSAGING_CLIENT } from './push/push-messaging.client';
import { createPushMessagingClient } from './push/push-messaging.factory';

@Module({
  imports: [forwardRef(() => AuthModule), PrismaModule, ConfigModule],
  controllers: [DeviceTokensController, NotificationsController],
  providers: [
    DeviceTokensService,
    NotificationsService,
    NotificationEventsService,
    NotificationRemindersService,
    NotificationPushService,
    {
      provide: PUSH_MESSAGING_CLIENT,
      inject: [ConfigService],
      useFactory: createPushMessagingClient,
    },
    {
      provide: NOTIFICATION_DISPATCH_HOOK,
      inject: [NotificationPushService],
      useFactory: (
        pushService: NotificationPushService,
      ): NotificationDispatchHook => ({
        onNotificationCreated: async (notification) => {
          await pushService.dispatchNotification(notification);
        },
      }),
    },
  ],
  exports: [
    DeviceTokensService,
    NotificationEventsService,
    NotificationRemindersService,
    NotificationPushService,
    PUSH_MESSAGING_CLIENT,
  ],
})
export class NotificationsModule {}
