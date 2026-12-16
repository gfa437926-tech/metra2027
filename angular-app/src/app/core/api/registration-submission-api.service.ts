import { HttpClient, HttpContext, HttpHeaders } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { firstValueFrom } from 'rxjs';
import { isApiConfigured, metraConfig } from '../supabase/supabase.config';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { METRA_EXPECTED_USER_ID } from '../session/request-identity.context';

export interface RequestableRole {
  role_code: string;
  name_ar: string;
  name_en: string | null;
}

export interface RegistrationStatus {
  account_state: string | null;
  state_reason: string | null;
  request_id: string | null;
  request_status: string | null;
  submitted_at: string | null;
  review_note: string | null;
}

export interface RegistrationSubmission {
  firstName: string;
  fatherName: string;
  lastName: string;
  phone: string | null;
  roleCode: string;
  stationId: string;
  termsVersion: 'metra-terms-2026-11';
  idempotencyKey: string;
}

@Injectable({ providedIn: 'root' })
export class RegistrationSubmissionApiService {
  private readonly http = inject(HttpClient);
  private readonly auth = inject(SupabaseAuthService);

  get isConfigured(): boolean {
    return isApiConfigured() && this.auth.isConfigured;
  }

  async getRequestableRoles(expectedUserId: string): Promise<RequestableRole[]> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.get<RequestableRole[]>(
      `${metraConfig.apiBaseUrl}/api/v1/registration-roles`, { headers: requestAuth.headers, context: requestAuth.context }
    ));
  }

  async getMyStatus(expectedUserId: string): Promise<RegistrationStatus> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.get<RegistrationStatus>(
      `${metraConfig.apiBaseUrl}/api/v1/account/registration-status`, { headers: requestAuth.headers, context: requestAuth.context }
    ));
  }

  async submit(request: RegistrationSubmission, expectedUserId: string): Promise<unknown> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.post(
      `${metraConfig.apiBaseUrl}/api/v1/registration-requests`, request, { headers: requestAuth.headers, context: requestAuth.context }
    ));
  }

  private async authHeaders(expectedUserId: string): Promise<{ headers: HttpHeaders; context: HttpContext }> {
    if (!this.isConfigured) throw new Error('يلزم ضبط عنوان API وإعدادات Supabase العامة أولاً.');
    if (!expectedUserId?.trim()) throw new Error('هوية المستخدم المتوقعة غير صالحة.');
    const token = await this.auth.getAccessTokenForUser(expectedUserId);
    return {
      headers: new HttpHeaders({ Authorization: `Bearer ${token}` }),
      context: new HttpContext().set(METRA_EXPECTED_USER_ID, expectedUserId)
    };
  }
}
