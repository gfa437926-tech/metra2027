import { Injectable } from '@angular/core';
import {
  AuthChangeEvent,
  Session,
  createClient,
  SupabaseClient
} from '@supabase/supabase-js';
import { isSupabaseConfigured, metraConfig } from './supabase.config';

export interface MetraAuthIdentity {
  id: string;
  email: string;
}

/** Owns the browser-safe Supabase client. Only the public anon key is accepted. */
@Injectable({ providedIn: 'root' })
export class SupabaseAuthService {
  private readonly client: SupabaseClient | null = isSupabaseConfigured()
    ? createClient(metraConfig.supabaseUrl, metraConfig.supabaseAnonKey, {
        auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
      })
    : null;

  get isConfigured(): boolean {
    return this.client !== null;
  }

  async signUpWithPassword(email: string, password: string): Promise<boolean> {
    if (!this.client) throw new Error('إعدادات Supabase العامة غير مكتملة.');
    const { data, error } = await this.client.auth.signUp({ email, password });
    if (error) throw new Error('تعذر إنشاء الحساب. تحقق من البريد الإلكتروني وسياسة كلمة المرور.');
    if (!data.user) throw new Error('لم يؤكد مزود الهوية إنشاء الحساب.');
    return Boolean(data.session?.access_token);
  }

  async signInWithPassword(email: string, password: string): Promise<void> {
    if (!this.client) throw new Error('إعدادات Supabase العامة غير مكتملة.');
    const { error } = await this.client.auth.signInWithPassword({ email, password });
    if (error) throw new Error('تعذر تسجيل الدخول. تحقق من البريد وكلمة المرور وحالة الحساب.');
  }

  async getCurrentUser(): Promise<MetraAuthIdentity | null> {
    if (!this.client) return null;
    const { data, error } = await this.client.auth.getUser();
    if (error) throw new Error('تعذر التحقق من المستخدم الحالي.');
    const user = data.user;
    return user?.id && user.email ? { id: user.id, email: user.email } : null;
  }

  async getCurrentUserEmail(): Promise<string | null> {
    return (await this.getCurrentUser())?.email ?? null;
  }

  async getAccessToken(): Promise<string | null> {
    if (!this.client) return null;
    const { data, error } = await this.client.auth.getSession();
    if (error) throw new Error('تعذر قراءة جلسة الدخول الحالية.');
    return data.session?.access_token ?? null;
  }

  /** Return a token cryptographically verified by Supabase for the expected account. */
  async getAccessTokenForUser(expectedUserId: string): Promise<string> {
    if (!this.client) throw new Error('إعدادات Supabase العامة غير مكتملة.');
    if (!expectedUserId.trim()) throw new Error('هوية المستخدم المتوقعة غير صالحة.');

    const { data: sessionData, error: sessionError } = await this.client.auth.getSession();
    if (sessionError) throw new Error('تعذر قراءة جلسة الدخول الحالية.');
    const token = sessionData.session?.access_token;
    if (!token) throw new Error('انتهت جلسة الدخول. أعد تسجيل الدخول.');

    // Verify the exact token that will be sent, rather than separately reading
    // the current user and risking an account switch between the two calls.
    const { data: userData, error: userError } = await this.client.auth.getUser(token);
    if (userError || userData.user?.id !== expectedUserId) {
      throw new Error('تغير الحساب أثناء تجهيز الطلب. أعد المحاولة من الحساب الحالي.');
    }
    return token;
  }

  onAuthStateChange(
    listener: (event: AuthChangeEvent, session: Session | null) => void
  ): () => void {
    if (!this.client) return () => undefined;
    const { data } = this.client.auth.onAuthStateChange(listener);
    return () => data.subscription.unsubscribe();
  }

  async signOut(): Promise<void> {
    if (!this.client) return;
    const { error } = await this.client.auth.signOut();
    if (error) throw new Error('تعذر إنهاء جلسة الدخول.');
  }
}
