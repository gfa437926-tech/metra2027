import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:metra_mobile/core/auth/metra_auth.dart';

String legacyKey(String role) {
  final payload = base64Url.encode(utf8.encode(jsonEncode({'role': role})))
      .replaceAll('=', '');
  return 'header.$payload.signature';
}

void main() {
  group('Backend mode authentication isolation', () {
    test('local mode never enables Supabase authentication', () {
      expect(isSupabaseAuthEnabledForMode('local'), isFalse);
    });

    test('only explicit Supabase mode enables Supabase authentication', () {
      expect(isSupabaseAuthEnabledForMode('supabase'), isTrue);
      expect(isSupabaseAuthEnabledForMode('nitc'), isFalse);
    });

    test('unknown modes fail closed instead of enabling remote auth', () {
      expect(isSupabaseAuthEnabledForMode(''), isFalse);
      expect(isSupabaseAuthEnabledForMode('production'), isFalse);
      expect(isSupabaseAuthEnabledForMode('typo'), isFalse);
    });
  });

  group('Supabase client key validation', () {
    test('accepts a non-empty publishable key', () {
      expect(isSupabasePublishableKey('sb_publishable_example'), isTrue);
      expect(isSupabasePublishableKey('sb_publishable_'), isFalse);
    });

    test('accepts only legacy anon JWT role', () {
      expect(isSupabasePublishableKey(legacyKey('anon')), isTrue);
      expect(isSupabasePublishableKey(legacyKey('service_role')), isFalse);
      expect(isSupabasePublishableKey('not-a-jwt'), isFalse);
    });
  });
  testWidgets('local login explains the preconfigured active bootstrap account requirement',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MetraLoginScreen(onLocalSignIn: (_) async {}),
      ),
    );

    expect(
      find.text(
        'يتطلب حساباً محلياً واحداً مهيأ مسبقاً ونشطاً في metra_local؛ لا ينشئ التطبيق حسابات. يُحفظ الرمز في التخزين الآمن ولا تُحفظ كلمة المرور.',
      ),
      findsOneWidget,
    );
    expect(find.text('نسيت كلمة المرور؟'), findsNothing);
  });

}
