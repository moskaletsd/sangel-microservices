import 'reflect-metadata';
import { app } from './app';
import { backfillCompanyIds } from './config/backfill-company-ids';
import { AppDataSource } from './config/database';
import { settings } from './config/settings';
import { prepareOutbox, setupExchanges, startOutbox } from 'event-bus';
import { flushErrorReporting, initErrorReporting, reportError } from '@sangel/error-reporting';

async function bootstrap() {
  initErrorReporting('order-service');
  try {
    await AppDataSource.initialize();
    const prepareOnly = process.env.DB_PREPARE_ONLY === 'true';
    if (prepareOnly || process.env.DB_AUTO_PREPARE !== 'false') {
      await AppDataSource.synchronize();
      await prepareOutbox(AppDataSource);
      await backfillCompanyIds();
    }
    if (prepareOnly) {
      await AppDataSource.destroy();
      return;
    }
    console.log('Order Service: Database connected');

    await setupExchanges();
    await startOutbox(AppDataSource, false);
    console.log('Order Service: RabbitMQ exchanges configured');

    app.listen(settings.port, () => {
      console.log(`Order Service running on http://localhost:${settings.port}`);
      console.log(`   Health: http://localhost:${settings.port}/health`);
    });
  } catch (error) {
    console.error('Order Service failed to start:', error);
    reportError(error);
    await flushErrorReporting();
    process.exit(1);
  }
}

bootstrap();
