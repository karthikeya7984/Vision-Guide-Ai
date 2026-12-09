import type { NextFunction, Request, Response } from 'express';
import multer from 'multer';

export class AppError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

export function notFound(_request: Request, response: Response): void {
  response.status(404).json({
    error: { code: 'NOT_FOUND', message: 'No endpoint matches this path.' },
  });
}

export function errorHandler(
  error: unknown,
  _request: Request,
  response: Response,
  _next: NextFunction,
): void {
  if (error instanceof AppError) {
    response.status(error.status).json({
      error: { code: error.code, message: error.message },
    });
    return;
  }

  if (error instanceof multer.MulterError) {
    response.status(400).json({
      error: {
        code: error.code,
        message:
          error.code === 'LIMIT_FILE_SIZE'
            ? 'The image is too large. Send a smaller file.'
            : 'The image upload failed.',
      },
    });
    return;
  }

  const message = error instanceof Error ? error.message : 'Unknown error';
  console.error('Unhandled error:', message);
  response.status(500).json({
    error: {
      code: 'INTERNAL_ERROR',
      message: 'The server hit an unexpected error.',
    },
  });
}
