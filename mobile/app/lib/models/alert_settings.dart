import 'package:yala_flood_app/config/app_config.dart';

/// การตั้งค่าของผู้ใช้ เก็บใน SharedPreferences (รวมภาษา 4 ภาษา: th / en / zh / ms และโหมดการแสดงผล)
class AlertSettings {
  const AlertSettings({
    this.selectedAmphoeTh,
    this.selectedTumbonTh,
    this.warningLevel = AppConfig.defaultWarningLevel,
    this.dangerLevel = AppConfig.defaultDangerLevel,
    this.quietMode = false,
    this.pushEnabled = true,
    this.rainScoreEnabled = true,
    this.refreshMinutes = 15,
    this.languageCode = 'th',
    this.largeTextMode = false,
    this.themeMode = 'system',
  });

  final String? selectedAmphoeTh;
  final String? selectedTumbonTh;
  final int warningLevel;
  final int dangerLevel;
  final bool quietMode;
  final bool pushEnabled;
  final bool rainScoreEnabled;
  final int refreshMinutes;

  /// รหัสภาษา UI และแผนที่: 'th' | 'en' | 'zh' | 'ms'
  final String languageCode;

  /// โหมดตัวอักษรใหญ่สำหรับผู้สูงอายุ (เสริมจาก iOS Dynamic Type)
  final bool largeTextMode;

  /// โหมดการแสดงผล: 'system' | 'light' | 'dark'
  final String themeMode;

  AlertSettings copyWith({
    String? selectedAmphoeTh,
    String? selectedTumbonTh,
    bool clearAmphoe = false,
    bool clearTumbon = false,
    int? warningLevel,
    int? dangerLevel,
    bool? quietMode,
    bool? pushEnabled,
    bool? rainScoreEnabled,
    int? refreshMinutes,
    String? languageCode,
    bool? largeTextMode,
    String? themeMode,
  }) =>
      AlertSettings(
        selectedAmphoeTh:
            clearAmphoe ? null : (selectedAmphoeTh ?? this.selectedAmphoeTh),
        selectedTumbonTh:
            clearTumbon ? null : (selectedTumbonTh ?? this.selectedTumbonTh),
        warningLevel: warningLevel ?? this.warningLevel,
        dangerLevel: dangerLevel ?? this.dangerLevel,
        quietMode: quietMode ?? this.quietMode,
        pushEnabled: pushEnabled ?? this.pushEnabled,
        rainScoreEnabled: rainScoreEnabled ?? this.rainScoreEnabled,
        refreshMinutes: refreshMinutes ?? this.refreshMinutes,
        languageCode: languageCode ?? this.languageCode,
        largeTextMode: largeTextMode ?? this.largeTextMode,
        themeMode: themeMode ?? this.themeMode,
      );

  AlertSettings clearAmphoe() => AlertSettings(
        selectedAmphoeTh: null,
        selectedTumbonTh: null,
        warningLevel: warningLevel,
        dangerLevel: dangerLevel,
        quietMode: quietMode,
        pushEnabled: pushEnabled,
        rainScoreEnabled: rainScoreEnabled,
        refreshMinutes: refreshMinutes,
        languageCode: languageCode,
        largeTextMode: largeTextMode,
        themeMode: themeMode,
      );

  Map<String, dynamic> toJson() => {
        'selectedAmphoeTh': selectedAmphoeTh,
        'selectedTumbonTh': selectedTumbonTh,
        'warningLevel': warningLevel,
        'dangerLevel': dangerLevel,
        'quietMode': quietMode,
        'pushEnabled': pushEnabled,
        'rainScoreEnabled': rainScoreEnabled,
        'refreshMinutes': refreshMinutes,
        'languageCode': languageCode,
        'largeTextMode': largeTextMode,
        'themeMode': themeMode,
      };

  factory AlertSettings.fromJson(Map<String, dynamic> json) {
    final lang = json['languageCode']?.toString() ?? 'th';
    final validLang = const {'th', 'en', 'zh', 'ms'}.contains(lang) ? lang : 'th';
    final rawTheme = json['themeMode']?.toString() ?? 'system';
    final validTheme =
        const {'system', 'light', 'dark'}.contains(rawTheme) ? rawTheme : 'system';
    return AlertSettings(
      selectedAmphoeTh: json['selectedAmphoeTh'] as String?,
      selectedTumbonTh: json['selectedTumbonTh'] as String?,
      warningLevel: _intOr(json['warningLevel'], AppConfig.defaultWarningLevel),
      dangerLevel: _intOr(json['dangerLevel'], AppConfig.defaultDangerLevel),
      quietMode: json['quietMode'] as bool? ?? false,
      pushEnabled: json['pushEnabled'] as bool? ?? true,
      rainScoreEnabled: json['rainScoreEnabled'] as bool? ?? true,
      refreshMinutes: _intOr(json['refreshMinutes'], 15),
      languageCode: validLang,
      largeTextMode: json['largeTextMode'] as bool? ?? false,
      themeMode: validTheme,
    );
  }

  static int _intOr(dynamic value, int fallback) =>
      value is num ? value.toInt() : fallback;
}
