import { HttpClient, HttpContext, HttpHeaders } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { firstValueFrom } from 'rxjs';
import { isApiConfigured, metraConfig } from '../supabase/supabase.config';
import { SupabaseAuthService } from '../supabase/supabase-auth.service';
import { METRA_EXPECTED_USER_ID } from '../session/request-identity.context';

export interface AssignableStationRole {
  role_code: 'observer' | 'station_auditor';
  name_ar: string;
  name_en: string | null;
}

export interface StationAssignmentSubmission {
  userId: string;
  roleCode: 'observer' | 'station_auditor';
  reason: string;
  validFrom: string;
  validTo: string | null;
}

@Injectable({ providedIn: 'root' })
export class StationAssignmentApiService {
  private readonly http = inject(HttpClient);
  private readonly auth = inject(SupabaseAuthService);

  get isConfigured(): boolean {
    return isApiConfigured() && this.auth.isConfigured;
  }

  async getAssignableRoles(stationId: string, expectedUserId: string): Promise<AssignableStationRole[]> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.get<AssignableStationRole[]>(
      `${metraConfig.apiBaseUrl}/api/v1/stations/${encodeURIComponent(stationId)}/assignable-roles`,
      { headers: requestAuth.headers, context: requestAuth.context }
    ));
  }

  async request(stationId: string, request: StationAssignmentSubmission, expectedUserId: string): Promise<unknown> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.post(
      `${metraConfig.apiBaseUrl}/api/v1/stations/${encodeURIComponent(stationId)}/assignments`,
      {
        userId: request.userId,
        roleCode: request.roleCode,
        reason: request.reason,
        validFrom: request.validFrom,
        validTo: request.validTo
      },
      { headers: requestAuth.headers, context: requestAuth.context }
    ));
  }

  async decide(
    stationId: string, assignmentId: string, decision: 'approve' | 'reject', note: string, expectedUserId: string
  ): Promise<unknown> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.post(
      `${metraConfig.apiBaseUrl}/api/v1/stations/${encodeURIComponent(stationId)}/assignments/${encodeURIComponent(assignmentId)}/decision`,
      { decision, note: note || null },
      { headers: requestAuth.headers, context: requestAuth.context }
    ));
  }


  async revoke(stationId: string, assignmentId: string, reason: string, expectedUserId: string): Promise<unknown> {
    const requestAuth = await this.authHeaders(expectedUserId);
    return firstValueFrom(this.http.post(
      `${metraConfig.apiBaseUrl}/api/v1/stations/${encodeURIComponent(stationId)}/assignments/${encodeURIComponent(assignmentId)}/revoke`,
      { reason },
      { headers: requestAuth.headers, context: requestAuth.context }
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
