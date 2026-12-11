import 'media_format.dart';

class AppSettings {
  const AppSettings({
    this.floatingBubbleEnabled = false,
    this.defaultFormat = MediaFormat.mp4,
    this.autoDownloadOnShare = true,
  });

  final bool floatingBubbleEnabled;
  final MediaFormat defaultFormat;
  final bool autoDownloadOnShare;

  AppSettings copyWith({
    bool? floatingBubbleEnabled,
    MediaFormat? defaultFormat,
    bool? autoDownloadOnShare,
  }) {
    return AppSettings(
      floatingBubbleEnabled:
          floatingBubbleEnabled ?? this.floatingBubbleEnabled,
      defaultFormat: defaultFormat ?? this.defaultFormat,
      autoDownloadOnShare: autoDownloadOnShare ?? this.autoDownloadOnShare,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'floatingBubbleEnabled': floatingBubbleEnabled,
      'defaultFormat': defaultFormat.name,
      'autoDownloadOnShare': autoDownloadOnShare,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      floatingBubbleEnabled: json['floatingBubbleEnabled'] as bool? ?? false,
      defaultFormat: MediaFormat.fromString(json['defaultFormat'] as String?),
      autoDownloadOnShare: json['autoDownloadOnShare'] as bool? ?? true,
    );
  }
}
