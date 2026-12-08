import { Prisma } from '@prisma/client';
import type { ErrorRequestHandler, RequestHandler } from 'express';
import { ZodError } from 'zod';
import { AppError, zodFieldErrors, type ErrorCode } from '../lib/errors';
import { logger } from '../lib/logger';

export interface ApiErrorBody {
  error: {
    code: ErrorCode;
    message: string;
    fieldErrors?: Record<string, string[]>;
    details?: unknown;
    requestId: string;
  };
}

export const notFoundHandler: RequestHandler = (_req, _res, next) => {
  next(new AppError(404, 'NOT_FOUND', 'This API route does not exist.'));
};

/**
 * Central error handler. Converts known failures into the documented error shape and hides
 * everything else behind a generic message, so stack traces, SQL and file paths never leak.
 */
export const errorHandler: ErrorRequestHandler = (err: unknown, req, res, _next) => {
  const requestId = String(req.id ?? '');
  const send = (status: number, body: Omit<ApiErrorBody['error'], 'requestId'>) => {
    if (res.headersSent) return;
    res.status(status).json({ error: { ...body, requestId } } satisfies ApiErrorBody);
  };

  if (err instanceof AppError) {
    return send(err.status, {
      code: err.code,
      message: err.message,
      ...(err.fieldErrors ? { fieldErrors: err.fieldErrors } : {}),
      ...(err.details !== undefined ? { details: err.details } : {}),
    });
  }

  if (err instanceof ZodError) {
    return send(400, {
      code: 'VALIDATION_ERROR',
      message: 'Some fields are invalid.',
      fieldErrors: zodFieldErrors(err),
    });
  }

  // body-parser errors carry a `type`.
  if (typeof err === 'object' && err !== null && 'type' in err) {
    const type = (err as { type?: string }).type;
    if (type === 'entity.parse.failed') {
      return send(400, { code: 'VALIDATION_ERROR', message: 'The request body is not valid JSON.' });
    }
    if (type === 'entity.too.large') {
      return send(413, { code: 'PAYLOAD_TOO_LARGE', message: 'The request body is too large.' });
    }
  }

  if (err instanceof Prisma.PrismaClientKnownRequestError && err.code === 'P2002') {
    return send(409, { code: 'CONFLICT', message: 'A record with these details already exists.' });
  }

  logger.error({ err, requestId, method: req.method, path: req.path }, 'Unhandled error');
  return send(500, { code: 'INTERNAL_ERROR', message: 'Something went wrong on our side. Please try again.' });
};
