# بناء نسخة تجريبية قابلة للتثبيت — METRA Flutter

## Android (APK تجريبي)

ملفات Android الأصلية موجودة بالفعل في المستودع. لا تشغّل `flutter create` ولا تعِد توليد ملفات المنصة.

```bash
cd flutter-app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

الناتج المحلي المعتاد: `build/app/outputs/flutter-apk/app-debug.apk`.

نسخة debug مخصصة للاختبار وليست إصدار متجر. إصدار الإنتاج يتطلب keystore وتوقيعاً آمناً خارج المستودع، ثم اختبار تثبيت وتشغيل على جهاز Android فعلي.

## iOS

يتطلب macOS وXcode:

```bash
cd flutter-app
flutter pub get
flutter build ios --debug --no-codesign
```

## الإعداد قبل التشغيل

يلزم API متاح ومهيأ ومصدر مصادقة متوافق مع الخادم. الفرع Flutter الحالي يستخدم Supabase؛ فرع PostgreSQL المحلي يستخدم JWT محلياً مختلفاً. لا تعتبر النسخة قابلة للتشغيل مع PostgreSQL المحلي قبل توحيد عقد المصادقة وإكمال دورة الهوية المحلية. راجع `INTEGRATION_AUDIT.md`.

لا تضع service-role أو مفاتيح توقيع JWT أو كلمات مرور قاعدة البيانات داخل التطبيق أو المستودع.
