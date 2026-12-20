# مطابقة النماذج القديمة مع واجهات Flutter — جرد أولي موثق

> هذا الجرد مستخرج من ملفات HTML وJavaScript النصية الموجودة في جذر المستودع. لا يمثل استخراج ملف RAR؛ الأرشيف موجود في المستودع لكن محتواه الثنائي لم يُفك في هذه المراجعة. يجب استكمال المطابقة بعد استخراج الأرشيف وفحص بقية ملفات JS.

## 1. النماذج التي يجب نقلها وعدم حذفها قبل المطابقة

| الملف القديم | وجهة Flutter المقترحة | عناصر مؤكدة من المصدر |
|---|---|---|
| `hourly_reports.html` | `07-hourly-observation` | 36 حقلاً/عنصراً بما فيها وقت UTC، الحرارة، الضغط، الرطوبة، الرياح، الرؤية، الطقس، الهطول، الغيوم، الملاحظات والإقرار |
| `daily.html` | `08-daily-observation` | 32 حقلاً/عنصراً، أنواع التقرير 24h/06utc/18utc، درجات الحرارة، الهطول والثلج، الظواهر، التبخر والشمس والرياح والرطوبة |
| `weather_phenomena.html` و`phenomena.html` | `09-phenomena-observation` | نوع الظاهرة، بدء/إيقاف/إيقاف مؤقت، startTime/endTime، الملاحظات، المرشحات والحالة والتصدير |
| `rainfall_reports.html` | `10-rainfall-form` | وقت محلي وUTC، كمية المطر، عمق الثلج، تاريخ الرصد، إقرار المسؤولية |
| `soil-send.html` | `11-soil-temperature` | UTC، درجات التربة 5/10/20/50 سم، ملاحظات، إقرار |
| `h_climate_send.html` | `12-hourly-climate-catalog` | UTC، dry/wet temp، RH، vapor pressure، dew point، wind direction/speed، average wind، cloud cover، notes، agreement |
| `agricultural_reports.html` | `13-agricultural-observations` | 31 حقلاً/عنصراً: حرارة الهواء والتربة، الرطوبة، التبخر، الشمس، السحب، المطر، الرياح، الندى والضباب والبرد والعاصفة الرملية |
| `fix.html` | `14-device-faults` | نوع جهاز/قياس، وصف العطل، التاريخ، الشدة، صور متعددة، استعجال، إدخال يدوي |
| `fix-tel.html` | `15-communications-faults` | 9 أنواع نماذج: هاتف، برج، قمر صناعي، فاكس، حاسوب، محمول، طابعة، شبكة، Wi-Fi |
| `it.html` | `16-it-faults` | بيانات المبلّغ والنشرة والمجال ونوع المشكلة والوصف والاستعجال، ومقترحات تعديل/إضافة/نقص حقول |
| `daily_reports.html`, `hourly_reports.html`, `soil_temperature.html`, `climate_hourly_reports.html` | `18-reports-and-analytics` | تصفية حسب المحطة والتاريخ/الشهر/السنة، تحديث، طباعة وتصدير |
| `manager-dashboard.html`, `manag-net.html`, `it-maneger.html` | `19-station-audit`, `23-station-administration`, `24-authority-access` | إدارة مستخدمين وطلبات تسجيل وتقارير وأعطال ورسائل وسجل نشاط وتذكيرات وإحصاءات ونسخ احتياطية |
| `telecom-manager.html`, `workshop-manager.html` | `15-communications-faults`, `14-device-faults` | بحث وتصفية وتحديث حالة وتعيين مسؤول ونسبة تقدم وتاريخ حل ومرفقات وملاحظات |
| `index.html` | `02-login-and-auth`, `03-registration-request` | تسجيل الدخول والتسجيل واستعادة الوصول؛ الاسم الأول واسم الأب والكنية والمحطة والدور والبريد والهاتف وكلمة المرور وتأكيدها وموافقة الشروط |
| `main.html`, `rec-main.html` | `04-home-dashboard`, `25-notifications` | لوحة رئيسية، ظواهر، إشعارات وتحديث |
| `weather_analytics.html`, `agricultural_reports.html` | `18-reports-and-analytics` | اختيار محطات وفترات/تواريخ وأوقات وتحليل ومؤشرات |

## 2. الرصد اليومي — الحقول المؤكدة من daily.html

- `currentDate` — التاريخ، مطلوب.
- `reportType` — أحد 24h أو 06utc أو 18utc.
- `minTemp`, `maxTemp` — مطلوبان، النمط القديم `^-?\d{2}\.\d$`.
- `precipitation` — مطلوب، `^\d{3}\.\d$`.
- `snowThickness` — مطلوب، `^\d{3}$`.
- `precipitationTrace` — اختياري، T أو t أو فارغ.
- الظواهر: `thunderstorm`, `hail`, `snow`, `rain`, `frost`, `fog`, `mist`, `dustStorm`, `blowingDust`, `haze`, `stormyWind`.
- `evaporation`, `sunshineDuration` — مطلوبان، خانتان عشريتان ورقم عشري واحد.
- `sunshinePercentage` — مطلوب، 3 أرقام.
- `maxGustSpeed`, `maxGustDirection` — مطلوبان، رقمان.
- `maxGustTime` — مطلوب، HH.t وفق النمط القديم.
- `maxHumidity` — مطلوب، 3 أرقام.
- `maxHumidityTime`, `minHumidityTime` — مطلوبان، HH.t وفق النمط القديم.
- `minHumidity` — مطلوب، رقمان في HTML القديم؛ يجب التحقق من دالة التحقق المقابلة قبل تثبيت هذا القيد.
- `observerNotes` — اختياري.
- `responsibilityAgreement` — مطلوب.

ملاحظة مهمة: `daily_validation.js` يدعم الرمز `#` كقيمة عدم توفر في عدد من الحقول، ويتضمن تحققاً للعلاقة بين درجات الحرارة. يجب نقل سلوك عدم توفر البيانات وقواعد العلاقة، لا الاكتفاء بأنماط HTML الظاهرة.

### قاعدة إلزامية حسب نوع التقرير اليومي

استخرجت `daily_fields_control.js` و`daily_validation.js`، وتبين أن النموذج القديم لا يطلب جميع الحقول لكل أنواع التقرير:

- `24h`: الحقول الإلزامية: `minTemp`, `maxTemp`, `precipitation`, `snowThickness`, `evaporation`, `sunshineDuration`, `sunshinePercentage`, `maxGustSpeed`, `maxGustDirection`, `maxGustTime`, `maxHumidity`, `maxHumidityTime`, `minHumidity`, `minHumidityTime`، إضافة إلى التاريخ وإقرار المسؤولية.
- `06utc` و`18utc`: الحقول الإلزامية: `minTemp`, `maxTemp`, `precipitation`, `snowThickness`، إضافة إلى التاريخ وإقرار المسؤولية.
- في 06/18 UTC يخفي المصدر القديم أقسام الظواهر الجوية والتبخر/سطوع الشمس والرياح والرطوبة، ويعطل حقولها ويزيل قيمها غير المعلّمة كعدم توفر.
- الرمز `#` مقبول كعلامة عدم توفر في الحقول التي يدعمها التحقق القديم؛ يجب عدم تحويله إلى صفر.
- تحقق .NET الحالي كان يطبق مجموعة 24h على كل الأنواع. عولج ذلك في مسار PR #95، وأضيف اختيار موحد في Flutter ومسارات الإظهار الشرطي في PR #96. كلاهما ما زال مسودة ولم يدمج أو يثبت CI نجاحه بعد.

## 3. الرصد الساعي — الحقول المؤكدة من hourly_reports.html

- `utcTime` مطلوب.
- `dryTemp`, `wetTemp`: مطلوبان، يقبلان # أو إشارة اختيارية ورقمين وعشرياً واحداً.
- `stationPressure`, `seaLevelPressure`: مطلوبان، # أو أربعة أرقام وعشرياً واحداً.
- `pressureSlope`: اختياري، # أو رقم/رقمين وعشري واحد.
- `pressureShape`: اختياري، قيمة من 0 إلى 8 أو #.
- `relativeHumidity`: مطلوب، # أو 1–3 أرقام.
- `vaporPressure`, `vaporPressureDiff`: اختياريان، # أو رقمين وعشري واحد.
- `dewPoint`: مطلوب، # أو إشارة اختيارية ورقمان وعشري واحد.
- `windDirection`, `windSpeed`: مطلوبان؛ الاتجاه والسرعة # أو 1–2 رقم.
- `avgWindDirection`, `avgWindSpeed`: اختياريان.
- `visibility`: مطلوب، # أو 1–3 أرقام.
- `currentWeather`, `pastWeather`: اختياريان.
- `precipitationAmount`: اختياري، # أو 3 أرقام وعشري واحد.
- `totalCloudCover`: مطلوب.
- الطبقات: cloud1 إلى cloud4، كمية/نوع/ارتفاع بحسب الحقول الموجودة؛ نوع السحب حتى 50 محرفاً والارتفاع # أو حتى 3 أرقام.
- `cover12`, `cover123`: مطلوبان، 0–8 أو #.
- `observerNotes`: اختياري.
- `responsibilityAgreement`: مطلوب.

ملف `hourly-send.js` يجعل بعض حقول الضغط والهطول مشروطة بوقت UTC؛ يجب نقل قاعدة إظهار/إلزام الحقول المرتبطة بوقت الرصد. لا تعتبر required الثابت في HTML هو القاعدة الكاملة.

## 4. المناخ الزراعي — الحقول المؤكدة من agricultural_reports.html

- `reportDate` مطلوب.
- درجات حرارة: `avgAirTemp`, `maxAirTemp`, `minAirTemp`, `minTemp2m`, `maxSoilSurfaceTemp`, `minSoilSurfaceTemp`.
- الرطوبة: `avgHumidity`, `minHumidity`.
- ضغط البخار: `avgEsE`, `minEsE`.
- `sunshineHours`, `totalCloudCover`, `lowCloudCover`, `precipitation`, `maxWindSpeed`, `classAEvaporation`, `avgWindSpeed2m`.
- درجات التربة: `avgSoilTemp5cm`, `avgSoilTemp10cm`, `avgSoilTemp20cm`, `avgSoilTemp50cm`, `fieldSoilTemp5cm`, `fieldSoilTemp10cm`.
- `logEvaporation`.
- اختيارات مطلوبة: `dew`, `fog`, `hail`, `sandstorm`.
- `observerNotes` اختياري، `responsibilityAgreement` مطلوب.

معظم الحقول العددية اختيارية في HTML، لكن لها أنماط تنسيق محددة؛ يجب نقلها كما هي والتحقق من قواعد الأعمال الإضافية في ملفات JS.

## 5. النماذج الفنية والأعطال

### أعطال الأجهزة — fix.html
يتضمن اختيار نوع جهاز/أداة من مجموعة تشمل مستشعر الحرارة والرطوبة والضغط وسرعة/اتجاه الرياح والمطر والمرسل اللاسلكي والمودم والطاقة الشمسية ومقاييس يدوية وأدوات أخرى. حقول التقرير: `failureDescription` مطلوب، `failureDate` مطلوب، `failureSeverity` مطلوب، `failureImage` متعدد الصور، `urgentRepair` اختياري. يوجد نموذج قياس يدوي منفصل بنوع القياس والمشكلة والوصف والتاريخ والشدة.

### أعطال الاتصالات والمعدات — fix-tel.html
أنواع النماذج: الهاتف، البرج، القمر الصناعي، الفاكس، الحاسوب، المحمول، الطابعة، الشبكة، Wi-Fi. كل نموذج يتضمن نوع الجهاز، العلامة/الماركة أو الارتفاع للبرج، نوع المشكلة، وصفاً مطلوباً، وعلامة استعجال.

### أعطال تقنية المعلومات — it.html
حقول البلاغ: `reporterName`, `reporterPosition`, `reporterPhone`, `bulletinType`, `problemField`, `problemType`, `problemDescription`, `problemUrgency`.
حقول اقتراح تغيير/تصحيح النماذج: `fieldName`, `suggestedName`, `currentValue`, `expectedValue`, `currentUnit`, `correctUnit`, `currentMask`, `suggestedMask`, `fieldConditions`, `conditionIssue`, `extraFieldName`, `whyExtra`, `missingFieldName`, `fieldImportance`, `extraDetails`.

## 6. إدارة الأعطال

`telecom-manager.html` يتضمن حالات: معلق، قيد المراجعة، تم الإصلاح، ملغي؛ نوع الجهاز، الاستعجال، وصف العطل، بيانات الجهاز بصيغة JSON، وملاحظات التحديث.
`workshop-manager.html` يتضمن حالة العطل، الإسناد إلى شخص، تقدم 0–100 بخطوات 10، تاريخ الحل المتوقع، ملاحظات، استعجال، متابعة، وملفات إضافية.

## 7. ما لا يزال مطلوباً قبل الحذف

1. استخراج ملف RAR وفهرسة الملفات الموجودة داخله، بما فيها قواعد البيانات والنماذج والحقول والاعتمادات.
2. فحص بقية ملفات JS التي تدير النماذج والتقارير والتسجيل والإدارة؛ هذه الوثيقة لا تغطي كل دوالها.
3. مطابقة DTOs وAPI الحالية في .NET مع الحقول القديمة، وتحديد الحقول التي لا يوجد لها عقد.
4. استكمال تنفيذ Flutter واختبار تكافؤ البيانات والتحقق.
5. بعد إثبات التكافؤ فقط، تُزال ملفات HTML/JS/CSS القديمة وAngular وSupabase حسب جرد الحذف.

## 8. ضوابط عدم فقد البيانات

- الرمز # في النماذج القديمة يعني غالباً عدم توفر القيمة ويحوّل في بعض عمليات الإرسال إلى null؛ لا تستبدله بصفر أو سلسلة فارغة دون قاعدة واضحة.
- التوقيت UTC والمحلي حقول مختلفة؛ لا تدمجهما أو تحوّل أحدهما للآخر بصمت.
- الإقرار بالمسؤولية جزء من بعض النماذج ويجب أن يبقى مطلوباً حيث يطلبه المصدر.
- روابط WhatsApp والمشاركة ليست بديلاً عن حفظ السجل الخادمي.
- وجود demo/test-data أو معاينة محلية لا يثبت إرسالاً فعلياً إلى PostgreSQL.
- لا تُنشأ جداول أو migrations أو RPCs جديدة من هذا الجرد؛ أي تغيير قاعدة بيانات يحتاج موافقة صريحة.
