import { HttpClient, HttpContext, HttpHeaders, HttpParams } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { firstValueFrom } from 'rxjs';
import { isApiConfigured, metraConfig } from '../supabase/supabase.config';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { METRA_EXPECTED_USER_ID } from '../session/request-identity.context';

export interface StationUserItem {
  user_id: string;
  first_name: string;
  father_name: string | null;
  last_name: string;
  phone: string | null;
  account_state: string | null;
  state_reason: string | null;
  assignment_id: string;
  assignment_role_code: string;
  assignment_status: string;
  valid_from: string;
  valid_to: string | null;
  station_id: string;
  role_name_ar: string | null;
  role_name_en: string | null;
}

@Injectable({ providedIn: 'root' })
export class StationUserDirectoryApiService {
  private readonly http = inject(HttpClient);
  private readonly auth = inject(SupabaseAuthService);

  get isConfigured(): boolean {
    return isApiConfigured() && this.auth.isConfigured;
  }

  async getUsers(stationId: string, expectedUserId: string, limit = 250): Promise<StationUserItem[]> {
    if (!this.isConfigured) throw new Error('يلزم ضبط عنوان API وإعدادات Supabase العامة أولاً.');
    if (!this.isUuid(stationId)) throw new Error('يجب اختيار محطة صحيحة أولاً.');
    if (!expectedUserId?.trim()) throw new Error('هوية المستخدم المتوقعة غير صالحة.');
    if (!Number.isInteger(limit) || limit < 1 || limit > 500) throw new Error('حد المستخدمين غير صالح.');
    const token = await this.auth.getAccessTokenForUser(expectedUserId);
    const headers = new HttpHeaders({ Authorization: `Bearer ${token}` });
    const context = new HttpContext().set(METRA_EXPECTED_USER_ID, expectedUserId);
    const params = new HttpParams().set('limit', String(limit));
    return firstValueFrom(this.http.get<StationUserItem[]>(
      `${metraConfig.apiBaseUrl}/api/v1/stations/${encodeURIComponent(stationId)}/users`,
      { headers, context, params }
    ));
  }

  private isUuid(value: string): boolean {
    return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(value);
  }
}
