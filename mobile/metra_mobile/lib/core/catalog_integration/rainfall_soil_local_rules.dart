/// Local-only validation semantics for legacy rainfall and soil forms.
/// No network calls or invented server contracts are performed here.
class RainfallSoilLocalRules {
  RainfallSoilLocalRules._();

  static DecimalFieldParse parseOptionalDecimal(Object? raw) {
    if (raw == null || raw.toString().trim().isEmpty) {
      return const DecimalFieldParse.absent();
    }
    final value = num.tryParse(raw.toString().trim());
    if (value == null || !value.isFinite) {
      return const DecimalFieldParse.invalid();
    }
    return DecimalFieldParse.present(value);
  }

  static bool isValidObservationDate(String value) {
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) return false;
    final parsed = DateTime.tryParse(value);
    if (parsed == null) return false;
    return parsed.year.toString().padLeft(4, '0') == value.substring(0, 4) &&
        parsed.month.toString().padLeft(2, '0') == value.substring(5, 7) &&
        parsed.day.toString().padLeft(2, '0') == value.substring(8, 10);
  }

  /// Legacy rainfall bulletin window, evaluated using the station device's
  /// local clock (08:30–09:30 inclusive).
  static bool isRainfallSubmissionWindowOpen(DateTime localNow) {
    final minutes = localNow.hour * 60 + localNow.minute;
    return minutes >= (8 * 60 + 30) && minutes <= (9 * 60 + 30);
  }

  /// Validates the local time entered for a legacy rainfall bulletin.
  /// The permitted interval is inclusive: 08:30 through 09:30.
  static bool isValidRainfallReportTime(String value) {
    if (value.length != 5 || value.codeUnitAt(2) != 58) return false;
    for (final index in [0, 1, 3, 4]) {
      final digit = value.codeUnitAt(index);
      if (digit < 48 || digit > 57) return false;
    }
    final hour = int.parse(value.substring(0, 2));
    final minute = int.parse(value.substring(3, 5));
    if (hour > 23 || minute > 59) return false;
    final totalMinutes = hour * 60 + minute;
    return totalMinutes >= (8 * 60 + 30) &&
        totalMinutes <= (9 * 60 + 30);
  }

  static bool isFutureObservationDate(String value) {
    if (!isValidObservationDate(value)) return false;
    final parsed = DateTime.parse(value);
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    final now = DateTime.now();
    return day.isAfter(DateTime(now.year, now.month, now.day));
  }

  /// Legacy rainfall form allows only today or the immediately preceding day.
  static bool isRainfallObservationDateAllowed(
    String value, {
    DateTime? localNow,
  }) {
    if (!isValidObservationDate(value)) return false;
    final parsed = DateTime.parse(value);
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    final now = localNow ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    return !day.isBefore(yesterday) && !day.isAfter(today);
  }

  static void _requireObservationDate(
    Map<String, Object?> values,
    Map<String, String> errors,
  ) {
    final date = values['observationDate']?.toString().trim() ?? '';
    if (date.isEmpty) {
      errors['observationDate'] = 'تاريخ الرصد مطلوب';
    } else if (!isValidObservationDate(date)) {
      errors['observationDate'] = 'أدخل تاريخاً صالحاً بصيغة YYYY-MM-DD';
    } else if (!isRainfallObservationDateAllowed(date)) {
      errors['observationDate'] = 'يُسمح بتاريخ اليوم أو اليوم السابق فقط';
    }
  }

  static Map<String, String> validateRainfall(Map<String, Object?> values) {
    final errors = <String, String>{};
    _requireObservationDate(values, errors);
    final localTime = values['localTime']?.toString().trim() ?? '';
    if (localTime.isEmpty) {
      errors['localTime'] = 'وقت الرصد المحلي مطلوب';
    } else if (!isValidRainfallReportTime(localTime)) {
      errors['localTime'] = 'وقت النشرة يجب أن يكون بين 08:30 و09:30 صباحاً';
    }
    if (values['responsibilityAgreement'] != true) {
      errors['responsibilityAgreement'] = 'يجب الموافقة على الإقرار قبل المتابعة';
    }

    const patterns = <String, String>{
      'rainAmount': r'^\d{3}\.\d$',
      'snowDepth': r'^\d{3}$',
    };
    for (final entry in patterns.entries) {
      final raw = values[entry.key]?.toString().trim() ?? '';
      if (raw == '#') continue;
      if (raw.isEmpty) {
        errors[entry.key] = 'هذا الحقل مطلوب أو أدخل # لعدم توفر القياس';
        continue;
      }
      final parsed = num.tryParse(raw);
      if (parsed == null || !parsed.isFinite || !RegExp(entry.value).hasMatch(raw)) {
        errors[entry.key] = entry.key == 'rainAmount'
            ? 'أدخل كمية الهطول بالتنسيق ###.# أو #'
            : 'أدخل سماكة الثلوج بالتنسيق ### أو #';
      } else if (parsed < 0 ||
          parsed > (entry.key == 'rainAmount' ? 999.9 : 999)) {
        errors[entry.key] = 'القيمة خارج النطاق المسموح';
      }
    }
    return errors;
  }

  static bool _isLegacySoilTemperatureFormat(String value) {
    if (value == '#') return true;
    var unsigned = value;
    if (unsigned.startsWith('+') || unsigned.startsWith('-')) {
      unsigned = unsigned.substring(1);
    }
    final separator = unsigned.indexOf('.');
    if (separator < 1 ||
        separator > 2 ||
        separator != unsigned.lastIndexOf('.') ||
        unsigned.length - separator != 2) {
      return false;
    }
    for (var index = 0; index < unsigned.length; index++) {
      if (index == separator) continue;
      final digit = unsigned.codeUnitAt(index);
      if (digit < 48 || digit > 57) return false;
    }
    return true;
  }

  static Map<String, String> validateSoil(Map<String, Object?> values) {
    final errors = <String, String>{};
    const utcTimes = ['00', '06', '12', '18'];
    final utc = values['utcTime']?.toString().trim() ?? '';
    if (!utcTimes.contains(utc)) {
      errors['utcTime'] = 'اختر توقيت UTC من 00 أو 06 أو 12 أو 18';
    }
    if (values['responsibilityConfirmed'] != true) {
      errors['responsibilityConfirmed'] = 'يجب تأكيد المسؤولية قبل المتابعة';
    }
    for (final id in ['soilTemp5cm', 'soilTemp10cm', 'soilTemp20cm', 'soilTemp50cm']) {
      final raw = values[id]?.toString().trim() ?? '';
      if (raw.isEmpty) {
        errors[id] = 'درجة الحرارة مطلوبة أو أدخل # عند عدم توفر القياس';
        continue;
      }
      if (raw == '#') continue;
      final parsed = num.tryParse(raw);
      if (!_isLegacySoilTemperatureFormat(raw) ||
          parsed == null ||
          !parsed.isFinite ||
          parsed < -20 ||
          parsed > 50) {
        errors[id] = 'أدخل درجة بالتنسيق ±dd.d ضمن -20.0 إلى +50.0 أو #';
      }
    }
    return errors;
  }
}

class DecimalFieldParse {
  const DecimalFieldParse._(this.kind, this.value);
  const DecimalFieldParse.absent() : this._(DecimalFieldParseKind.absent, null);
  const DecimalFieldParse.invalid() : this._(DecimalFieldParseKind.invalid, null);
  const DecimalFieldParse.present(num value)
      : this._(DecimalFieldParseKind.present, value);

  final DecimalFieldParseKind kind;
  final num? value;
  bool get isAbsent => kind == DecimalFieldParseKind.absent;
  bool get isInvalid => kind == DecimalFieldParseKind.invalid;
  bool get isPresent => kind == DecimalFieldParseKind.present;
  bool get isRecordedZero => isPresent && value == 0;
}

enum DecimalFieldParseKind { absent, invalid, present }
).hasMatch(value)) return false;
    final parts = value.split(':');
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return false;
    }
    final totalMinutes = hour * 60 + minute;
    return totalMinutes >= (8 * 60 + 30) &&
        totalMinutes <= (9 * 60 + 30);
  }

  static bool isFutureObservationDate(String value) {
    if (!isValidObservationDate(value)) return false;
    final parsed = DateTime.parse(value);
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    final now = DateTime.now();
    return day.isAfter(DateTime(now.year, now.month, now.day));
  }

  static void _requireObservationDate(
    Map<String, Object?> values,
    Map<String, String> errors,
  ) {
    final date = values['observationDate']?.toString().trim() ?? '';
    if (date.isEmpty) {
      errors['observationDate'] = 'تاريخ الرصد مطلوب';
    } else if (!isValidObservationDate(date)) {
      errors['observationDate'] = 'أدخل تاريخاً صالحاً بصيغة YYYY-MM-DD';
    } else if (isFutureObservationDate(date)) {
      errors['observationDate'] = 'لا يُقبل تاريخ رصد في المستقبل';
    }
  }

  static Map<String, String> validateRainfall(Map<String, Object?> values) {
    final errors = <String, String>{};
    _requireObservationDate(values, errors);
    if (values['responsibilityAgreement'] != true) {
      errors['responsibilityAgreement'] = 'يجب الموافقة على الإقرار قبل المتابعة';
    }

    const patterns = <String, String>{
      'rainAmount': r'^\d{3}\.\d$',
      'snowDepth': r'^\d{3}$',
    };
    for (final entry in patterns.entries) {
      final raw = values[entry.key]?.toString().trim() ?? '';
      if (raw == '#') continue;
      if (raw.isEmpty) {
        errors[entry.key] = 'هذا الحقل مطلوب أو أدخل # لعدم توفر القياس';
        continue;
      }
      final parsed = num.tryParse(raw);
      if (parsed == null || !parsed.isFinite || !RegExp(entry.value).hasMatch(raw)) {
        errors[entry.key] = entry.key == 'rainAmount'
            ? 'أدخل كمية الهطول بالتنسيق ###.# أو #'
            : 'أدخل سماكة الثلوج بالتنسيق ### أو #';
      } else if (parsed < 0 ||
          parsed > (entry.key == 'rainAmount' ? 999.9 : 999)) {
        errors[entry.key] = 'القيمة خارج النطاق المسموح';
      }
    }
    return errors;
  }

  static Map<String, String> validateSoil(Map<String, Object?> values) {
    final errors = <String, String>{};
    const utcTimes = ['00', '06', '12', '18'];
    final utc = values['utcTime']?.toString().trim() ?? '';
    if (!utcTimes.contains(utc)) {
      errors['utcTime'] = 'اختر توقيت UTC من 00 أو 06 أو 12 أو 18';
    }
    if (values['responsibilityConfirmed'] != true) {
      errors['responsibilityConfirmed'] = 'يجب تأكيد المسؤولية قبل المتابعة';
    }
    for (final id in ['soilTemp5cm', 'soilTemp10cm', 'soilTemp20cm', 'soilTemp50cm']) {
      final raw = values[id]?.toString().trim() ?? '';
      if (raw.isEmpty) {
        errors[id] = 'درجة الحرارة مطلوبة أو أدخل # عند عدم توفر القياس';
        continue;
      }
      if (raw == '#') continue;
      final parsed = num.tryParse(raw);
      if (parsed == null || !parsed.isFinite || parsed < -20 || parsed > 50) {
        errors[id] = 'أدخل درجة بين -20.0 و50.0 أو # عند عدم توفر القياس';
      }
    }
    return errors;
  }
}

class DecimalFieldParse {
  const DecimalFieldParse._(this.kind, this.value);
  const DecimalFieldParse.absent() : this._(DecimalFieldParseKind.absent, null);
  const DecimalFieldParse.invalid() : this._(DecimalFieldParseKind.invalid, null);
  const DecimalFieldParse.present(num value)
      : this._(DecimalFieldParseKind.present, value);

  final DecimalFieldParseKind kind;
  final num? value;
  bool get isAbsent => kind == DecimalFieldParseKind.absent;
  bool get isInvalid => kind == DecimalFieldParseKind.invalid;
  bool get isPresent => kind == DecimalFieldParseKind.present;
  bool get isRecordedZero => isPresent && value == 0;
}

enum DecimalFieldParseKind { absent, invalid, present }
