import { HttpContextToken } from '@angular/common/http';

/** Authenticated identity captured when an API request is created. */
export const METRA_EXPECTED_USER_ID = new HttpContextToken<string | null>(() => null);
