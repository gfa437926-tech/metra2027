# بناء نسخة تجريبية قابلة للتثبيت — METRA Flutter

## Android (APK تجريبي)

ملفات Android الأصلية موجودة بالفعل في المستودع. لا تشغّل `flutter create` ولا تعِد توليد ملفات المنصة.

```bash
cd flutter-app
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
flutter build apk --release
```

النواتج المحلية:
- `build/app/outputs/flutter-apk/app-debug.apk`
- `build/app/outputs/flutter-apk/app-release.apk`

أضيف إلى CI بناء APK بنمط `release` ورفعه كأثر منفصل باسم `metra-flutter-android-pilot-release-config-shell`. إعداد Gradle الحالي يوقّع نمط release بمفتاح debug لأغراض التثبيت التجريبي الداخلي فقط؛ لذلك هذه **حزمة Pilot Release غير صالحة للنشر في المتجر** وليست إصدار إنتاج موقّعاً بمفتاح المؤسسة. لا تضع keystore أو كلمات مروره في المستودع أو CI logs. إصدار الإنتاج يتطلب إعداد أسرار توقيع محمية خارج المستودع، ثم اختبار تثبيت وتشغيل على جهاز Android فعلي.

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
