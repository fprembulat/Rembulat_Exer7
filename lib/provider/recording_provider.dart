import 'package:flutter/material.dart';
import '../model/recording_log.dart';

class RecordingProvider extends ChangeNotifier {
  final List<RecordingLog> _logs = [];

  List<RecordingLog> get logs => List.unmodifiable(_logs);

  void addLog(RecordingLog log) {
    _logs.insert(0, log); // newest first
    notifyListeners();
  }
}