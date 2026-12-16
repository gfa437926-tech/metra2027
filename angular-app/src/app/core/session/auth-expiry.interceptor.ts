import { HttpErrorResponse, HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { catchError, throwError } from 'rxjs';
import { MetraSessionService } from '../session/metra-session.service';
import { METRA_EXPECTED_USER_ID } from './request-identity.context';

/** Expire the browser session on an API 401; authorization failures (403) remain distinct. */
export const authExpiryInterceptor: HttpInterceptorFn = (request, next) => {
  const session = inject(MetraSessionService);
  // Bind a 401 to the exact session generation that dispatched this request.
  // Comparing only user IDs is insufficient when the same user signs out and
  // back in: a delayed response from the previous token must not expire the new session.
  const requestGeneration = session.getGeneration();
  const authTokenGeneration = session.getAuthTokenGeneration();
  return next(request).pipe(
    catchError((error: unknown) => {
      if (error instanceof HttpErrorResponse && error.status === 401) {
        const expectedUserId = request.context.get(METRA_EXPECTED_USER_ID);
        // Only a request explicitly bound to the current account may expire that session.
        // Missing identity context fails closed and cannot invalidate an unrelated session.
        if (expectedUserId && session.isGenerationCurrent(requestGeneration) &&
            session.isAuthTokenGenerationCurrent(authTokenGeneration) &&
            session.user()?.userId === expectedUserId) {
          void session.handleSessionExpired();
        }
      }
      return throwError(() => error);
    })
  );
};
