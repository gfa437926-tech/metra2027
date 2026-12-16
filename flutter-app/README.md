# METRA 2027 — Flutter

المسار المعتمد لتطبيق Flutter داخل المستودع هو `flutter-app/`. يحتوي المستودع على ملفات Android وiOS الأصلية؛ **لا تشغّل `flutter create`** ولا تعِد توليد مجلدات المنصات.

## المتطلبات
- Flutter stable SDK.
- Android SDK لبناء Android.
- Xcode لبناء iOS على macOS.

## التشغيل والاختبار
من داخل هذا المجلد:

```bash
flutter pub get
flutter analyze
flutter test
flutter run \
  --dart-define=METRA_API_BASE_URL=https://your-api-host \
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

## البناء
```bash
flutter build apk \
  --dart-define=METRA_API_BASE_URL=https://your-api-host \
  --dart-define=METRA_SUPABASE_URL=https://your-project.supabase.co \
  --dart-define=METRA_SUPABASE_PUBLISHABLE_KEY=your-publishable-key
```

يتطلب إصدار المتاجر إعداد توقيع release خارج المستودع. نجاح debug build لا يثبت جاهزية الإنتاج.

## API والمصادقة وحدود التشغيل

عميل API في `lib/core/api/metra_api_client.dart`. يرسل Bearer token يوفّره مكوّن المصادقة. الفرع الحالي `work/flutter-canonical-consolidation` يستخدم Supabase email/password ويقرأ Supabase access token عند كل طلب. لا تضع مفتاح service-role أو أي سر خادمي داخل التطبيق.

**تنبيه تكامل:** فرع PostgreSQL المحلي المنفصل يستخدم JWT محلياً بمُصدر `metra-local`، وليس Supabase JWT. لا يمكن توصيل Flutter الحالي بذلك الخادم قبل توحيد عقد تسجيل الدخول والتجديد والخروج وحالة الحساب. راجع `INTEGRATION_AUDIT.md`. لا تتجاوز التحقق من JWT ولا تقبل رموزاً غير موثوقة.

العميل لا يتصل مباشرة بجداول PostgreSQL؛ كل الوصول التشغيلي يجب أن يمر عبر API والتحقق الخادمي من الصلاحيات والنطاق.

## حدود الميزات

وجود شاشة أو اختبار واجهة لا يعني اكتمال الوظيفة تشغيلياً. يوضح `INTEGRATION_AUDIT.md` الميزات التي تحتاج عقود API أو صلاحيات أو تكامل بيانات إضافياً. لا تعرض قيماً تجريبية على أنها رصد حقيقي، ولا تخترع إحداثيات محطات أو سجلات تشغيلية.

خريطة المحطات تعرض فقط الإحداثيات الصحيحة الواردة من دليل المحطات، ويجب الالتزام بسياسة مزود الخرائط وإسناد المصدر.
