import 'dotenv/config';

function readNumber(value: string | undefined, fallback: number): number {
  const parsed = Number(value);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

function readBoolean(value: string | undefined): boolean {
  return value === '1' || value?.toLowerCase() === 'true';
}

function readText(value: string | undefined): string | null {
  const trimmed = value?.trim();
  return trimmed ? trimmed : null;
}

const bucket = readText(process.env.S3_BUCKET);

export const config = {
  port: readNumber(process.env.PORT, 4000),
  corsOrigin: readText(process.env.CORS_ORIGIN) ?? '*',
  apiKey: readText(process.env.API_KEY),
  databaseUrl:
    readText(process.env.DATABASE_URL) ??
    'postgres://visionguide:visionguide@127.0.0.1:5432/visionguide',
  maxUploadBytes: readNumber(process.env.MAX_UPLOAD_MB, 8) * 1024 * 1024,
  storage: bucket
    ? {
        bucket,
        region: readText(process.env.S3_REGION) ?? 'us-east-1',
        endpoint: readText(process.env.S3_ENDPOINT),
        accessKeyId: readText(process.env.S3_ACCESS_KEY_ID),
        secretAccessKey: readText(process.env.S3_SECRET_ACCESS_KEY),
        forcePathStyle: readBoolean(process.env.S3_FORCE_PATH_STYLE),
      }
    : null,
  vlm: {
    provider: (readText(process.env.VLM_PROVIDER) ?? 'none').toLowerCase(),
    apiKey: readText(process.env.VLM_API_KEY),
    model: readText(process.env.VLM_MODEL),
    baseUrl: readText(process.env.VLM_BASE_URL),
  },
};

export type AppConfig = typeof config;
