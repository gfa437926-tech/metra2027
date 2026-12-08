import '../catalog/observation_field_catalogs.dart';
import '../drafts/observation_draft_store.dart';
import '../widgets/metra_observation_form.dart';
import 'catalog_form_type.dart';
import 'catalog_observation_repository.dart';
import 'catalog_submission_state.dart';
import 'rainfall_soil_local_rules.dart';

/// Local-only catalogue repository.
///
/// - Validates required fields and basic numeric shapes.
/// - Persists session drafts via [ObservationDraftStore] (no secrets).
/// - Never calls the network and never invents API routes.
class LocalCatalogObservationRepository
    implements CatalogObservationRepository {
  LocalCatalogObservationRepository({ObservationDraftStore? draftStore})
    : _drafts = draftStore ?? ObservationDraftStore.instance;

  final ObservationDraftStore _drafts;

  @override
  List<MetraObservationField> fieldsFor(CatalogFormType type) {
    return switch (type) {
      CatalogFormType.agricultural => ObservationFieldCatalogs.agricultural,
      CatalogFormType.hourlyClimate => ObservationFieldCatalogs.hourlyclimate,
      CatalogFormType.rainfall => ObservationFieldCatalogs.rainfall,
      CatalogFormType.soil => ObservationFieldCatalogs.soil,
      CatalogFormType.faultEquipment => ObservationFieldCatalogs.faultequipment,
      CatalogFormType.faultTelecom => ObservationFieldCatalogs.faulttelecom,
      CatalogFormType.faultIt => ObservationFieldCatalogs.faultit,
    };
  }

  @override
  Future<CatalogSubmissionResult> submitLocal({
    required CatalogFormType type,
    required String stationId,
    required Map<String, Object?> values,
  }) async {
    final trimmedStation = stationId.trim();
    if (trimmedStation.isEmpty) {
      return const CatalogSubmissionResult(
        phase: CatalogSubmissionPhase.failed,
        messageAr: 'معرف المحطة غير صالح.',
      );
    }

    final fields = fieldsFor(type);
    final errors = <String, String>{};

    // Domain-specific local rules first (rainfall/soil): do not treat blank
    // optional amounts as zero; require date + agreement.
    if (type == CatalogFormType.rainfall) {
      errors.addAll(RainfallSoilLocalRules.validateRainfall(values));
    } else if (type == CatalogFormType.soil) {
      errors.addAll(RainfallSoilLocalRules.validateSoil(values));
    } else if (values.containsKey('observationDate')) {
      // Shared calendar + not-future rule for other catalogue forms that use the field.
      final date = values['observationDate']?.toString().trim() ?? '';
      if (date.isNotEmpty) {
        if (!RainfallSoilLocalRules.isValidObservationDate(date)) {
          errors['observationDate'] = 'أدخل تاريخاً صالحاً بصيغة YYYY-MM-DD';
        } else if (RainfallSoilLocalRules.isFutureObservationDate(date)) {
          errors['observationDate'] = 'لا يُقبل تاريخ رصد في المستقبل';
        }
      }
    }

    if (type == CatalogFormType.faultEquipment) {
      final mode = values['reportMode']?.toString().trim();
      final requiredForMode = mode == 'بلاغ عطل جهاز'
          ? const ['stationType', 'measurementType', 'failureDescription', 'failureDate', 'failureSeverity']
          : mode == 'بلاغ عطل قياس يدوي'
              ? const [
                  'manualMeasurementType',
                  'manualMeasurementProblem',
                  'manualMeasurementDescription',
                  'manualMeasurementDate',
                  'manualMeasurementSeverity',
                ]
              : const <String>[];
      if (requiredForMode.isEmpty) {
        errors['reportMode'] = 'اختر نوع البلاغ أولاً';
      }
      if (mode == 'بلاغ عطل جهاز') {
        const measurementTypesByStation = <String, Set<String>>{
          'automatic': {
            'temperature_sensor', 'humidity_sensor', 'pressure_sensor',
            'wind_speed_sensor', 'wind_direction_sensor', 'rain_sensor',
            'wireless_transmitter', 'communication_modem', 'solar_panel',
          },
          'classic': {
            'thermometer', 'hygrometer', 'barometer', 'anemometer',
            'windvane', 'rain_gauge', 'pyranometer', 'heliograph',
            'visibility_meter',
          },
          'special': {
            'agricultural', 'marine', 'aviation', 'environmental',
            'research', 'early_warning',
          },
        };
        final stationType = values['stationType']?.toString().trim();
        final measurementType = values['measurementType']?.toString().trim();
        final allowed = measurementTypesByStation[stationType];
        if (allowed == null) {
          errors['stationType'] = 'اختر نوع المحطة';
        } else if (measurementType != null && measurementType.isNotEmpty &&
            !allowed.contains(measurementType)) {
          errors['measurementType'] = 'نوع الجهاز لا يتوافق مع نوع المحطة المختار';
        }
      }
      for (final fieldId in requiredForMode) {
        if ((values[fieldId]?.toString().trim() ?? '').isEmpty) {
          errors[fieldId] = 'هذا الحقل مطلوب لهذا النوع من البلاغ';
        }
      }
    } else if (type == CatalogFormType.faultIt) {
      final problemType = values['problemType']?.toString().trim();
      const requiredByProblemType = <String, List<String>>{
        'اسم الحقل': ['correctFieldName'],
        'قيمة الحقل': ['minValue', 'maxValue'],
        'الوحدة المستخدمة': ['correctUnit'],
        'قناع الإدخال': ['inputMask'],
        'الشروط الخاصة بالحقل': ['missingConditions'],
        'حقل زائد': ['extraFieldDetails'],
        'حقل ناقص': ['missingFieldDetails'],
        'مشكلة أخرى': ['otherProblemDetails'],
      };
      final requiredDetails = requiredByProblemType[problemType] ?? const <String>[];
      if (requiredDetails.isEmpty) {
        errors['problemType'] = 'اختر نوع المشكلة التقنية';
      }
      for (final fieldId in requiredDetails) {
        if ((values[fieldId]?.toString().trim() ?? '').isEmpty) {
          errors[fieldId] = 'هذا الحقل مطلوب لنوع المشكلة المختار';
        }
      }
    } else if (type == CatalogFormType.faultTelecom) {
      final category = values['deviceCategory']?.toString().trim();
      const requiredByCategory = <String, List<String>>{
        'هاتف': ['phoneType', 'phoneBrand'],
        'برج اتصالات': ['towerType', 'towerHeight'],
        'قمر صناعي': ['satelliteType', 'satelliteBrand'],
        'فاكس': ['faxType', 'faxBrand'],
        'كمبيوتر': ['computerType', 'computerBrand'],
        'لابتوب': ['laptopType', 'laptopBrand'],
        'طابعة': ['printerType', 'printerBrand'],
        'شبكة': ['networkType', 'networkBrand'],
        'واي فاي': ['wifiType', 'wifiBrand'],
      };
      final requiredForCategory = requiredByCategory[category] ?? const <String>[];
      if (requiredForCategory.isEmpty) {
        errors['deviceCategory'] = 'اختر فئة جهاز معتمدة';
      }
      for (final fieldId in requiredForCategory) {
        if ((values[fieldId]?.toString().trim() ?? '').isEmpty) {
          errors[fieldId] = 'هذا الحقل مطلوب لفئة الجهاز المختارة';
        }
      }
    }

    for (final field in fields) {
      if (errors.containsKey(field.id)) continue;
      final raw = values[field.id];
      if (field.kind == MetraFieldKind.boolean) {
        if (field.required && raw != true) {
          errors[field.id] = 'هذا الحقل مطلوب';
        }
        continue;
      }
      if (field.kind == MetraFieldKind.choice) {
        final text = raw?.toString().trim() ?? '';
        if (field.required && text.isEmpty) {
          errors[field.id] = 'هذا الحقل مطلوب';
        } else if (text.isNotEmpty) {
          final allowedChoices = field.choicesByDependency.isEmpty
              ? field.choices
              : field.choicesByDependency[
                    values[field.visibleWhenField]?.toString()] ??
                  const <String>[];
          if (allowedChoices.isNotEmpty && !allowedChoices.contains(text)) {
            errors[field.id] = 'قيمة غير معتمدة في القائمة';
          } else if (field.choicesByDependency.isNotEmpty &&
              allowedChoices.isEmpty) {
            errors[field.id] = 'لا توجد قائمة معتمدة لهذا الاختيار';
          }
        }
        continue;
      }

      final text = raw?.toString().trim() ?? '';
      if (field.required && text.isEmpty) {
        errors[field.id] = 'هذا الحقل مطلوب';
        continue;
      }
      if (text.isEmpty) continue;
      if (field.specialValues.contains(text)) continue;
      if (text.length < field.minLength) {
        errors[field.id] = 'الحد الأدنى ${field.minLength} محرف';
        continue;
      }
      if (text.length > field.maxLength) {
        errors[field.id] = 'الحد الأقصى ${field.maxLength} محرف';
        continue;
      }
      if (field.kind == MetraFieldKind.phone &&
          (text.length != 10 ||
              !text.startsWith('09') ||
              text.substring(2).codeUnits.any((unit) => unit < 48 || unit > 57))) {
        errors[field.id] = 'أدخل رقم هاتف صحيحاً بصيغة 09XXXXXXXX';
        continue;
      }
        final parsed = int.tryParse(text);
        if (parsed == null) {
          errors[field.id] = 'أدخل قيمة رقمية صحيحة';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      } else if (field.kind == MetraFieldKind.decimal) {
        final parsed = num.tryParse(text);
        if (parsed == null || !parsed.isFinite) {
          errors[field.id] = 'أدخل رقماً منتهياً وصالحاً';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      }
    }

    if (errors.isNotEmpty) {
      _drafts.save(
        stationId: trimmedStation,
        formType: type.code,
        values: values,
      );
      final first = errors.entries.first;
      return CatalogSubmissionResult(
        phase: CatalogSubmissionPhase.failed,
        messageAr:
            'تحقق من الحقول قبل المتابعة (${errors.length}): ${first.value}',
        values: values,
        validationErrors: errors,
      );
    }

    // Validated locally; server persistence still requires approved API contract.
    // Keep a station-scoped draft so the operator can resume after the contract lands.
    _drafts.save(
      stationId: trimmedStation,
      formType: type.code,
      values: values,
    );
    return CatalogSubmissionResult(
      phase: CatalogSubmissionPhase.awaitingApiContract,
      messageAr:
          'اكتمل التحقق المحلي لـ«${type.arabicTitle}». بانتظار عقد API معتمد قبل أي إرسال للخادم.',
      values: Map<String, Object?>.from(values),
    );
  }
}
).hasMatch(text)) {
        errors[field.id] = 'أدخل رقم هاتف صحيحاً بصيغة 09XXXXXXXX';
        continue;
      }

      if (field.kind == MetraFieldKind.integer) {
        final parsed = int.tryParse(text);
        if (parsed == null) {
          errors[field.id] = 'أدخل قيمة رقمية صحيحة';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      } else if (field.kind == MetraFieldKind.decimal) {
        final parsed = num.tryParse(text);
        if (parsed == null || !parsed.isFinite) {
          errors[field.id] = 'أدخل رقماً منتهياً وصالحاً';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      }
    }

    if (errors.isNotEmpty) {
      _drafts.save(
        stationId: trimmedStation,
        formType: type.code,
        values: values,
      );
      final first = errors.entries.first;
      return CatalogSubmissionResult(
        phase: CatalogSubmissionPhase.failed,
        messageAr:
            'تحقق من الحقول قبل المتابعة (${errors.length}): ${first.value}',
        values: values,
        validationErrors: errors,
      );
    }

    // Validated locally; server persistence still requires approved API contract.
    // Keep a station-scoped draft so the operator can resume after the contract lands.
    _drafts.save(
      stationId: trimmedStation,
      formType: type.code,
      values: values,
    );
    return CatalogSubmissionResult(
      phase: CatalogSubmissionPhase.awaitingApiContract,
      messageAr:
          'اكتمل التحقق المحلي لـ«${type.arabicTitle}». بانتظار عقد API معتمد قبل أي إرسال للخادم.',
      values: Map<String, Object?>.from(values),
    );
  }
}
).hasMatch(text)) {
        final parsed = int.tryParse(text);
        if (parsed == null) {
          errors[field.id] = 'أدخل قيمة رقمية صحيحة';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      } else if (field.kind == MetraFieldKind.decimal) {
        final parsed = num.tryParse(text);
        if (parsed == null || !parsed.isFinite) {
          errors[field.id] = 'أدخل رقماً منتهياً وصالحاً';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      }
    }

    if (errors.isNotEmpty) {
      _drafts.save(
        stationId: trimmedStation,
        formType: type.code,
        values: values,
      );
      final first = errors.entries.first;
      return CatalogSubmissionResult(
        phase: CatalogSubmissionPhase.failed,
        messageAr:
            'تحقق من الحقول قبل المتابعة (${errors.length}): ${first.value}',
        values: values,
        validationErrors: errors,
      );
    }

    // Validated locally; server persistence still requires approved API contract.
    // Keep a station-scoped draft so the operator can resume after the contract lands.
    _drafts.save(
      stationId: trimmedStation,
      formType: type.code,
      values: values,
    );
    return CatalogSubmissionResult(
      phase: CatalogSubmissionPhase.awaitingApiContract,
      messageAr:
          'اكتمل التحقق المحلي لـ«${type.arabicTitle}». بانتظار عقد API معتمد قبل أي إرسال للخادم.',
      values: Map<String, Object?>.from(values),
    );
  }
}
).hasMatch(text)) {
        errors[field.id] = 'أدخل رقم هاتف صحيحاً بصيغة 09XXXXXXXX';
        continue;
      }

      if (field.kind == MetraFieldKind.integer) {
        final parsed = int.tryParse(text);
        if (parsed == null) {
          errors[field.id] = 'أدخل قيمة رقمية صحيحة';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      } else if (field.kind == MetraFieldKind.decimal) {
        final parsed = num.tryParse(text);
        if (parsed == null || !parsed.isFinite) {
          errors[field.id] = 'أدخل رقماً منتهياً وصالحاً';
        } else if (field.minimum != null && parsed < field.minimum!) {
          errors[field.id] = 'القيمة أقل من الحد الأدنى (${field.minimum})';
        } else if (field.maximum != null && parsed > field.maximum!) {
          errors[field.id] = 'القيمة أكبر من الحد الأعلى (${field.maximum})';
        }
      }
    }

    if (errors.isNotEmpty) {
      _drafts.save(
        stationId: trimmedStation,
        formType: type.code,
        values: values,
      );
      final first = errors.entries.first;
      return CatalogSubmissionResult(
        phase: CatalogSubmissionPhase.failed,
        messageAr:
            'تحقق من الحقول قبل المتابعة (${errors.length}): ${first.value}',
        values: values,
        validationErrors: errors,
      );
    }

    // Validated locally; server persistence still requires approved API contract.
    // Keep a station-scoped draft so the operator can resume after the contract lands.
    _drafts.save(
      stationId: trimmedStation,
      formType: type.code,
      values: values,
    );
    return CatalogSubmissionResult(
      phase: CatalogSubmissionPhase.awaitingApiContract,
      messageAr:
          'اكتمل التحقق المحلي لـ«${type.arabicTitle}». بانتظار عقد API معتمد قبل أي إرسال للخادم.',
      values: Map<String, Object?>.from(values),
    );
  }
}
