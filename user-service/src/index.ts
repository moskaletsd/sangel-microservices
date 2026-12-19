import 'reflect-metadata';
import { app } from './app';
import { AppDataSource } from './config/database';
import { settings } from './config/settings';
import { startUserConsumer } from './consumers/company.consumer';
import { prepareOutbox, setupExchanges, startOutbox } from 'event-bus';
import { flushErrorReporting, initErrorReporting, reportError } from '@sangel/error-reporting';

async function bootstrap() {
  initErrorReporting('user-service');
  try {
    await AppDataSource.initialize();
    const prepareOnly = process.env.DB_PREPARE_ONLY === 'true';
    if (prepareOnly || process.env.DB_AUTO_PREPARE !== 'false') {
      await AppDataSource.synchronize();
      await prepareOutbox(AppDataSource);
    }
    if (prepareOnly) {
      await AppDataSource.destroy();
      return;
    }
    console.log('User Service: Database connected');

    await setupExchanges();
    await startOutbox(AppDataSource, false);
    await startUserConsumer();
    console.log('User Service: RabbitMQ connected');

    app.listen(settings.port, () => {
      console.log(`User Service running on http://localhost:${settings.port}`);
      console.log(`   Health: http://localhost:${settings.port}/health`);
      console.log(`   API: http://localhost:${settings.port}/api/v1`);
    });
  } catch (error) {
    console.error('User Service failed to start:', error);
    reportError(error);
    await flushErrorReporting();
    process.exit(1);
  }
}

bootstrap();
