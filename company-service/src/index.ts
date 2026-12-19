import 'reflect-metadata';
import { app } from './app';
import { backfillCompanyEvents } from './config/backfill-company-events';
import { AppDataSource } from './config/database';
import { settings } from './config/settings';
import { prepareOutbox, setupExchanges, startOutbox } from 'event-bus';
import { startCompanyConsumer } from './consumers/user.consumer';
import { flushErrorReporting, initErrorReporting, reportError } from '@sangel/error-reporting';

async function bootstrap() {
  initErrorReporting('company-service');
  try {
    await AppDataSource.initialize();
    const prepareOnly = process.env.DB_PREPARE_ONLY === 'true';
    if (prepareOnly || process.env.DB_AUTO_PREPARE !== 'false') {
      await AppDataSource.synchronize();
      await prepareOutbox(AppDataSource);
      await backfillCompanyEvents();
    }
    if (prepareOnly) {
      await AppDataSource.destroy();
      return;
    }
    console.log('Company Service: Database connected');

    await setupExchanges();
    await startOutbox(AppDataSource, false);
    console.log('Company Service: RabbitMQ exchanges configured');
    
    await startCompanyConsumer();
    console.log('Company Service: Consumer started');

    app.listen(settings.port, () => {
      console.log(`Company Service running on http://localhost:${settings.port}`);
      console.log(`  Health: http://localhost:${settings.port}/health`);
    });
  } catch (error) {
    console.error('Company Service failed to start:', error);
    reportError(error);
    await flushErrorReporting();
    process.exit(1);
  }
}

bootstrap();
