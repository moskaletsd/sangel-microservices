import 'reflect-metadata';
import { app } from './app';
import { backfillCompanyIds } from './config/backfill-company-ids';
import { AppDataSource } from './config/database';
import { settings } from './config/settings';
import { setupExchanges, startOutbox } from 'event-bus';
import { flushErrorReporting, initErrorReporting, reportError } from '@sangel/error-reporting';

async function bootstrap() {
  initErrorReporting('order-service');
  try {
    await AppDataSource.initialize();
    await backfillCompanyIds();
    console.log('Order Service: Database connected');

    await setupExchanges();
    await startOutbox(AppDataSource);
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