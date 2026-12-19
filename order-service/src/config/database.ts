import { readFileSync } from 'node:fs';
import { DataSource } from 'typeorm';
import { settings } from './settings';
import { Request } from '../entities/request.entity';
import { Review } from '../entities/review.entity';
import { Favorite } from '../entities/favorite.entity';

export const AppDataSource = new DataSource({
  type: 'postgres',
  host: settings.db.host,
  port: settings.db.port,
  username: settings.db.user,
  password: settings.db.password,
  database: settings.db.name,
  synchronize: false,
  ssl: process.env.DB_TLS_CA_FILE
    ? { ca: readFileSync(process.env.DB_TLS_CA_FILE, 'utf8'), rejectUnauthorized: true }
    : undefined,
  logging: settings.isDev,
  entities: [Request, Review, Favorite],
});
