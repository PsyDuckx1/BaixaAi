enum MediaFormat {
  mp4,
  audio;

  String get label => switch (this) {
    MediaFormat.mp4 => 'Vídeo MP4',
    MediaFormat.audio => 'Só Áudio',
  };

  static MediaFormat fromString(String? value) {
    return MediaFormat.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MediaFormat.mp4,
    );
  }
}
