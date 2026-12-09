import type { NextFunction, Request, Response } from 'express';

type Handler = (request: Request, response: Response, next: NextFunction) => Promise<unknown>;

/** Express 4 does not catch promise errors, so pass them to next(). */
export function asyncHandler(handler: Handler) {
  return (request: Request, response: Response, next: NextFunction): void => {
    void handler(request, response, next).catch(next);
  };
}
