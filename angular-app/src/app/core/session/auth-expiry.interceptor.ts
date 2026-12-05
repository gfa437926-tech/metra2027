import { HttpErrorResponse, HttpInterceptorFn } from '@angular/common/http';
import { inject } from '@angular/core';
import { catchError, throwError } from 'rxjs';
import { MetraSessionService } from '../session/metra-session.service';

/** Expire the browser session on an API 401; authorization failures (403) remain distinct. */
export const authExpiryInterceptor: HttpInterceptorFn = (request, next) => {
  const session = inject(MetraSessionService);
  return next(request).pipe(
    catchError((error: unknown) => {
      if (error instanceof HttpErrorResponse && error.status === 401) {
        void session.handleSessionExpired();
      }
      return throwError(() => error);
    })
  );
};
