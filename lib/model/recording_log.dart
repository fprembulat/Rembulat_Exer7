class RecordingLog {
  final String filePath;
  final double latitude;
  final double longitude;
  final double avgMotionIntensity;

  RecordingLog({
    required this.filePath,
    required this.latitude,
    required this.longitude,
    required this.avgMotionIntensity,
  });

  String get fileName => filePath.split('/').last;
  bool get isHighIntensity => avgMotionIntensity >= 15;
}