# جرد الحذف المقترح — قبل أي حذف

## القرار الحالي
لا توجد عمليات حذف ضمن هذا التغيير. هذه وثيقة جرد وحواجز أمان.

| النطاق | القرار | شرط السماح بالحذف |
|---|---|---|
| angular-app/ | إزالة لاحقاً | نقل كل واجهة وخدمة واختبار إلى Flutter/.NET ونجاح CI |
| HTML/JS/CSS في الجذر | إزالة لاحقاً | استخراج الحقول والتحقق والعمليات والاعتماديات ونقلها واختبارها |
| supabase-config.js وsupabase/ | إزالة لاحقاً | استبدال الوظائف وإثبات عدم وجود استدعاءات أو migrations لازمة |
| supabase_flutter ومصادقة Supabase في Flutter | إزالة لاحقاً | مصادقة .NET متعددة المستخدمين وجلسات واستعادة وصول لجميع المنصات |
| مزودات Supabase في .NET | إزالة لاحقاً | خدمات PostgreSQL مكافئة واختبارات تغطي كل عقد |
| نشر Angular | إزالة لاحقاً | Flutter Web build/deploy ناجح ومتحقق |
| ملفات Flutter Web HTML/JS | لا تحذف | لازمة لتشغيل Flutter Web |
| database migrations وPostgreSQL | لا تحذف بهذه المراجعة | مراجعة مستقلة وموافقة صريحة |

## جرد ملفات الجذر المرصودة

هذه قائمة الملفات القديمة التي يجب فحصها ونقل وظائفها قبل الحذف. ليست قائمة حذف فوري.

### HTML (24 ملفاً)
```text
agricultural_reports.html
climate_hourly_reports.html
daily.html
daily_reports.html
fix-tel.html
fix.html
h_climate_send.html
hourly_reports.html
index.html
it-maneger.html
it.html
main.html
manag-net.html
manager-dashboard.html
phenomena.html
rainfall_reports.html
rec-main.html
sidebar.html
soil-send.html
soil_temperature.html
telecom-manager.html
weather_analytics.html
weather_phenomena.html
workshop-manager.html
```

### JavaScript (53 ملفاً)
```text
agricultural_reports.js
agricultural_send.js
agricultural_stats.js
agricultural_validation_fix.js
auth-manager.js
auto-format-helpers.js
cloud-total-cover-validation.js
config.js
daily_autocomplete.js
daily_db.js
daily_fields_control.js
daily_json.js
daily_main.js
daily_settings.js
daily_stats.js
daily_validation.js
data-collector.js
database.js
enhanced-validation.js
fix-app.js
fix-form-handler.js
fix-send.js
fix-tel-main.js
fix-validation.js
form-handler.js
form-validation.js
h_climate_send.js
h_climate_stats.js
hourly-send.js
it-form-handler.js
it-popup.js
login.js
main.js
missing-data-handler.js
mobile_sidebar.js
pressure-management.js
rainfall-send.js
sidebar.js
soil-send.js
soil-validation.js
station-stats.js
stations-data.js
statistics-loader.js
submit-handler.js
submit-hourly.js
supabase-config.js
traffic-monitor.js
updated-paths.js
user-data.js
user-manager.js
whatsapp-handler.js
whatsapp-sender.js
whatsapp-share.js
```

### CSS (6 ملفات)
```text
agricultural_reports.css
daily_styles.css
h_climate_send.css
hourly.css
rainfall_reports.css
soil-send.css
```

### مجموعات ومجلدات
- `angular-app/`: 43 ملفاً في شجرة الفرع التي جرى فحصها؛ يزال المجلد بعد نقل الوظائف والخدمات والاختبارات.
- `supabase/`: يحتوي خمس migrations مرتبطة بمسار الرصد والمراجعة؛ لا تحذف قبل نقل وظائفها ومراجعة عقود PostgreSQL البديلة.
- `supabase-config.js`: ملف إعداد قديم مرشح للإزالة بعد إزالة كل مستهلكيه.
- `mobile/metra_mobile/web/`: ليس من ملفات Angular؛ تبقى ملفات Flutter Web اللازمة للبناء والتشغيل.

### ترتيب الحذف
1. تحليل تبعيات كل ملف JS مع HTML الذي يستدعيه، وحقول النماذج وقواعد التحقق التي ينفذها.
2. ربط كل نموذج بمواصفة Flutter واختبار تكافؤ الحقول والقيم.
3. نقل خدمة المصادقة والاتصال من Supabase إلى .NET/PostgreSQL والتحقق من عدم وجود استدعاءات وقت تشغيل.
4. تحويل بناء ونشر الويب إلى Flutter Web.
5. إزالة مجموعات Angular وHTML/JS/CSS القديمة بعد نجاح CI على جميع الوظائف المنقولة.

## ضوابط
- لا حذف لقاعدة بيانات أو migration أو RPC أو صلاحية.
- لا دمج PR.
- لا حذف لملف مصدر قديم قبل حفظه ومطابقة وظيفته.
- يجب استخراج ملف RAR وفهرسة النماذج والحقول والشروط وربطها بمواصفات الشاشات قبل اعتماد الحذف.
