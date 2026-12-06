import { HttpErrorResponse, HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { catchError, throwError } from 'rxjs';
import { MetraSessionService } from '../session/metra-session.service';
import { METRA_EXPECTED_USER_ID } from './request-identity.context';

/** Expire the browser session on an API 401; authorization failures (403) remain distinct. */
export const authExpiryInterceptor: HttpInterceptorFn = (request, next) => {
  const session = inject(MetraSessionService);
  return next(request).pipe(
    catchError((error: unknown) => {
      if (error instanceof HttpErrorResponse && error.status === 401) {
        const expectedUserId = request.context.get(METRA_EXPECTED_USER_ID);
        // Only a request explicitly bound to the current account may expire that session.
        // Missing identity context fails closed and cannot invalidate an unrelated session.
        if (expectedUserId && session.user()?.userId === expectedUserId) {
          void session.handleSessionExpired();
        }
      }
      return throwError(() => error);
    })
  );
};
