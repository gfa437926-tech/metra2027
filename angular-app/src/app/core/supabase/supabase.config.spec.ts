import { isAllowedServiceUrl } from './supabase.config';

describe('isAllowedServiceUrl', () => {
  it('allows HTTPS origins', () => {
    expect(isAllowedServiceUrl('https://api.example.test')).toBeTrue();
    expect(isAllowedServiceUrl('https://project.supabase.co')).toBeTrue();
  });

  it('allows HTTP only for loopback hosts', () => {
    expect(isAllowedServiceUrl('http://localhost:54321')).toBeTrue();
    expect(isAllowedServiceUrl('http://127.0.0.1:54321')).toBeTrue();
    expect(isAllowedServiceUrl('http://[::1]:54321')).toBeTrue();
  });

  it('rejects insecure non-loopback hosts', () => {
    expect(isAllowedServiceUrl('http://192.168.1.20:54321')).toBeFalse();
    expect(isAllowedServiceUrl('http://example.test')).toBeFalse();
  });

  it('rejects malformed URLs and embedded credentials', () => {
    expect(isAllowedServiceUrl('not a URL')).toBeFalse();
    expect(isAllowedServiceUrl('https://user:password@example.test')).toBeFalse();
  });
});
