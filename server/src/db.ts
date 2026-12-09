import { Pool } from 'pg';
import { config } from './config.js';
import { AppError } from './errors.js';

export const pool = new Pool({
  connectionString: config.databaseUrl,
  max: 10,
  connectionTimeoutMillis: 5000,
});

const schema = `
CREATE TABLE IF NOT EXISTS routes (
  id uuid PRIMARY KEY,
  name text NOT NULL,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS environments (
  id uuid PRIMARY KEY,
  name text NOT NULL,
  notes text,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE routes ADD COLUMN IF NOT EXISTS environment_id uuid
  REFERENCES environments(id) ON DELETE SET NULL;

CREATE TABLE IF NOT EXISTS landmarks (
  id uuid PRIMARY KEY,
  route_id uuid NOT NULL REFERENCES routes(id) ON DELETE CASCADE,
  seq integer NOT NULL,
  name text NOT NULL,
  note text,
  image_key text,
  latitude double precision,
  longitude double precision,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS landmarks_route_idx ON landmarks (route_id, seq);

CREATE TABLE IF NOT EXISTS route_points (
  id bigserial PRIMARY KEY,
  route_id uuid NOT NULL REFERENCES routes(id) ON DELETE CASCADE,
  seq integer NOT NULL,
  latitude double precision NOT NULL,
  longitude double precision NOT NULL,
  heading double precision,
  recorded_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS route_points_route_id_idx
  ON route_points (route_id, seq);

CREATE TABLE IF NOT EXISTS images (
  id uuid PRIMARY KEY,
  storage_key text NOT NULL,
  content_type text NOT NULL,
  byte_size integer NOT NULL,
  description text,
  created_at timestamptz NOT NULL DEFAULT now()
);
`;

export async function initSchema(): Promise<void> {
  await pool.query(schema);
}

/** Run a query and turn a lost connection into a clear 503 error. */
export async function query<T extends object>(
  text: string,
  values: unknown[] = [],
): Promise<T[]> {
  try {
    const result = await pool.query<T>(text, values);
    return result.rows;
  } catch (error) {
    if (error instanceof Error && /ECONNREFUSED|ENOTFOUND|timeout/i.test(error.message)) {
      throw new AppError(
        503,
        'DATABASE_UNAVAILABLE',
        'The database is not reachable. Start PostgreSQL and check DATABASE_URL.',
      );
    }
    throw error;
  }
}

export async function databaseIsUp(): Promise<boolean> {
  try {
    await pool.query('SELECT 1');
    return true;
  } catch {
    return false;
  }
}
