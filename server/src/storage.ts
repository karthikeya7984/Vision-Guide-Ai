import { randomUUID } from 'node:crypto';
import { GetObjectCommand, PutObjectCommand, S3Client } from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { config } from './config.js';
import { AppError } from './errors.js';

const storage = config.storage;

const client = storage
  ? new S3Client({
      region: storage.region,
      endpoint: storage.endpoint ?? undefined,
      forcePathStyle: storage.forcePathStyle,
      credentials:
        storage.accessKeyId && storage.secretAccessKey
          ? {
              accessKeyId: storage.accessKeyId,
              secretAccessKey: storage.secretAccessKey,
            }
          : undefined,
    })
  : null;

export function isStorageConfigured(): boolean {
  return client !== null && storage !== null;
}

function extensionFor(contentType: string): string {
  if (contentType === 'image/png') return 'png';
  if (contentType === 'image/webp') return 'webp';
  if (contentType === 'image/heic') return 'heic';
  return 'jpg';
}

/** Store one image and return its storage key. */
export async function putImage(bytes: Buffer, contentType: string): Promise<string> {
  if (!client || !storage) {
    throw new AppError(
      503,
      'STORAGE_NOT_CONFIGURED',
      'Image storage is off. Set S3_BUCKET and the S3 credentials on the server.',
    );
  }

  const now = new Date();
  const key = `images/${now.getUTCFullYear()}/${String(now.getUTCMonth() + 1).padStart(2, '0')}/${randomUUID()}.${extensionFor(contentType)}`;

  await client.send(
    new PutObjectCommand({
      Bucket: storage.bucket,
      Key: key,
      Body: bytes,
      ContentType: contentType,
    }),
  );

  return key;
}

/** Return a temporary link to one stored image. */
export async function imageUrl(key: string): Promise<string> {
  if (!client || !storage) {
    throw new AppError(
      503,
      'STORAGE_NOT_CONFIGURED',
      'Image storage is off. Set S3_BUCKET and the S3 credentials on the server.',
    );
  }

  return getSignedUrl(
    client,
    new GetObjectCommand({ Bucket: storage.bucket, Key: key }),
    { expiresIn: 3600 },
  );
}
