import 'media_format.dart';

enum AppThemeMode {
  light('light', 'Claro (Padrão)'),
  dark('dark', 'Escuro (Midnight Purple)'),
  system('system', 'Sistema');

  const AppThemeMode(this.jsonValue, this.label);

  final String jsonValue;
  final String label;

  static AppThemeMode fromString(String? value) {
    return AppThemeMode.values.firstWhere(
      (e) => e.jsonValue == value || e.name == value,
      orElse: () => AppThemeMode.light,
    );
  }
}

enum VideoQuality {
  best('best', 'Melhor', null),
  p1080('1080', 'Até 1080p', 1080),
  p720('720', 'Até 720p', 720),
  p480('480', 'Até 480p', 480);

  const VideoQuality(this.jsonValue, this.label, this.maxHeight);

  final String jsonValue;
  final String label;
  final int? maxHeight;

  static VideoQuality fromString(String? value) {
    return VideoQuality.values.firstWhere(
      (e) => e.jsonValue == value || e.name == value,
      orElse: () => VideoQuality.best,
    );
  }
}

enum SaveDirectoryMode {
  downloads('downloads', 'Downloads/BaixaAi'),
  movies('movies', 'Movies/BaixaAi');

  const SaveDirectoryMode(this.jsonValue, this.label);

  final String jsonValue;
  final String label;

  static SaveDirectoryMode fromString(String? value) {
    return SaveDirectoryMode.values.firstWhere(
      (e) => e.jsonValue == value || e.name == value,
      orElse: () => SaveDirectoryMode.downloads,
    );
  }
}

class AppSettings {
  const AppSettings({
    this.floatingBubbleEnabled = false,
    this.defaultFormat = MediaFormat.mp4,
    this.autoDownloadOnShare = true,
    this.themeMode = AppThemeMode.light,
    this.hasSeenTutorial = false,
    this.defaultQuality = VideoQuality.best,
    this.defaultShareOnly = false,
    this.saveDirectoryMode = SaveDirectoryMode.downloads,
    this.clipboardAutoDetect = true,
  });

  final bool floatingBubbleEnabled;
  final MediaFormat defaultFormat;
  final bool autoDownloadOnShare;
  final AppThemeMode themeMode;
  final bool hasSeenTutorial;
  final VideoQuality defaultQuality;
  final bool defaultShareOnly;
  final SaveDirectoryMode saveDirectoryMode;
  final bool clipboardAutoDetect;

  AppSettings copyWith({
    bool? floatingBubbleEnabled,
    MediaFormat? defaultFormat,
    bool? autoDownloadOnShare,
    AppThemeMode? themeMode,
    bool? hasSeenTutorial,
    VideoQuality? defaultQuality,
    bool? defaultShareOnly,
    SaveDirectoryMode? saveDirectoryMode,
    bool? clipboardAutoDetect,
  }) {
    return AppSettings(
      floatingBubbleEnabled:
          floatingBubbleEnabled ?? this.floatingBubbleEnabled,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      autoDownloadOnShare: autoDownloadOnShare ?? this.autoDownloadOnShare,
      themeMode: themeMode ?? this.themeMode,
      hasSeenTutorial: hasSeenTutorial ?? this.hasSeenTutorial,
      defaultQuality: defaultQuality ?? this.defaultQuality,
      defaultShareOnly: defaultShareOnly ?? this.defaultShareOnly,
      saveDirectoryMode: saveDirectoryMode ?? this.saveDirectoryMode,
      clipboardAutoDetect: clipboardAutoDetect ?? this.clipboardAutoDetect,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'floatingBubbleEnabled': floatingBubbleEnabled,
      'defaultFormat': defaultFormat.name,
      'autoDownloadOnShare': autoDownloadOnShare,
      'themeMode': themeMode.jsonValue,
      'hasSeenTutorial': hasSeenTutorial,
      'defaultQuality': defaultQuality.jsonValue,
      'defaultShareOnly': defaultShareOnly,
      'saveDirectoryMode': saveDirectoryMode.jsonValue,
      'clipboardAutoDetect': clipboardAutoDetect,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      floatingBubbleEnabled: json['floatingBubbleEnabled'] as bool? ?? false,
      defaultFormat: MediaFormat.fromString(json['defaultFormat'] as String?),
      autoDownloadOnShare: json['autoDownloadOnShare'] as bool? ?? true,
      themeMode: AppThemeMode.fromString(json['themeMode'] as String?),
      hasSeenTutorial: json['hasSeenTutorial'] as bool? ?? false,
      defaultQuality: VideoQuality.fromString(json['defaultQuality'] as String?),
      defaultShareOnly: json['defaultShareOnly'] as bool? ?? false,
      saveDirectoryMode: SaveDirectoryMode.fromString(
        json['saveDirectoryMode'] as String?,
      ),
      clipboardAutoDetect: json['clipboardAutoDetect'] as bool? ?? true,
    );
  }
}
