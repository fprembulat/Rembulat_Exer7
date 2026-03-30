import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:record/record.dart';
import 'package:sensors_plus/sensors_plus.dart';
import '../model/recording_log.dart';
import '../provider/recording_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // permission state
  bool _permissionsGranted = false;

  // recording
  final AudioRecorder _recorder = AudioRecorder();
  bool _isRecording = false;

  // playback
  final AudioPlayer _player = AudioPlayer();
  String? _playingPath;

  // location
  StreamSubscription<Position>? _locationSub;
  double _currentLat = 0;
  double _currentLng = 0;
  double _recordStartLat = 0;
  double _recordStartLng = 0;

  // accelerometer
  StreamSubscription<AccelerometerEvent>? _accelSub;
  final List<double> _magnitudes = [];

  // playbacklistener
  StreamSubscription<PlayerState>? _playerStateSub;

  @override
  void initState() {
    super.initState();
    _initPermissionsAndStreams();
  }

  @override
  void dispose() {
    _locationSub?.cancel();
    _accelSub?.cancel();
    _playerStateSub?.cancel();
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  // permissions

  Future<void> _initPermissionsAndStreams() async {
    bool allGranted = true;

    // microphone
    if (!await _recorder.hasPermission()) {
      allGranted = false;
    }

    // location
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      allGranted = false;
    } else {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        allGranted = false;
      }
    }

    setState(() => _permissionsGranted = allGranted);

    if (allGranted) {
      _startLocationStream();
      _startAccelerometerStream();
    }
  }

  // real-time location

  void _startLocationStream() {
    _locationSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
      ),
    ).listen((Position pos) {
      setState(() {
        _currentLat = pos.latitude;
        _currentLng = pos.longitude;
      });
    });
  }

  // accelerometer

  void _startAccelerometerStream() {
    _accelSub = accelerometerEventStream(
      samplingPeriod: const Duration(milliseconds: 250),
    ).listen((AccelerometerEvent event) {
      if (_isRecording) {
        final mag = sqrt(
          event.x * event.x + event.y * event.y + event.z * event.z,
        );
        _magnitudes.add(mag);
      }
    });
  }

  // start recording

  Future<void> _startRecording() async {
    if (_playingPath != null) return;

    final dir = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final filePath = '${dir.path}/recording_$timestamp.m4a';

    _magnitudes.clear();
    _recordStartLat = _currentLat;
    _recordStartLng = _currentLng;

    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: filePath,
    );

    setState(() => _isRecording = true);
  }

  // stop and save

  Future<void> _stopRecording() async {
    final path = await _recorder.stop();

    final avgIntensity = _magnitudes.isEmpty
        ? 0.0
        : _magnitudes.reduce((a, b) => a + b) / _magnitudes.length;

    if (path != null && mounted) {
      Provider.of<RecordingProvider>(context, listen: false).addLog(
        RecordingLog(
          filePath: path,
          latitude: _recordStartLat,
          longitude: _recordStartLng,
          avgMotionIntensity: avgIntensity,
        ),
      );
    }

    setState(() => _isRecording = false);
  }

  // playback

  Future<void> _playRecording(String filePath) async {
    if (_isRecording) return;

    if (_playingPath == filePath) {
      await _stopPlayback();
      return;
    }

    await _stopPlayback();
    setState(() => _playingPath = filePath);

    try {
      await _player.setFilePath(filePath);
      await _player.play();
    } catch (_) {}

    _playerStateSub?.cancel();
    _playerStateSub = _player.playerStateStream.listen((state) {
      if (state.processingState == ProcessingState.completed) {
        if (mounted) setState(() => _playingPath = null);
      }
    });
  }

  Future<void> _stopPlayback() async {
    await _player.stop();
    setState(() => _playingPath = null);
  }

  // UI

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ambience Logger'),
        backgroundColor: const Color.fromARGB(255, 255, 205, 227),
        foregroundColor: const Color.fromARGB(234, 255, 254, 248),
      ),
      body: !_permissionsGranted
          ? _buildPermissionDenied()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(height: 30),
                Center(child: _buildRecordButton()),
                const SizedBox(height: 16),
                Expanded(child: _buildLogList()),
              ],
            ),
    );
  }

  Widget _buildPermissionDenied() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.mic_off, size: 64, color: Color.fromARGB(255, 206, 113, 140)),
            const SizedBox(height: 16),
            const Text(
              'Microphone and location permissions are required.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _initPermissionsAndStreams,
              child: const Text('Grant Permissions'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecordButton() {
    final isRec = _isRecording;
    return OutlinedButton.icon(
      onPressed: isRec ? _stopRecording : _startRecording,
      
      label: Text(
        isRec ? 'Stop Recording' : 'Start Recording',
        style: TextStyle(color: isRec ? const Color.fromARGB(255, 194, 69, 115) : const Color.fromARGB(221, 231, 132, 155)),
      ),
      icon: Icon(
        isRec ? Icons.stop : Icons.play_arrow,
        color: isRec ? const Color.fromARGB(255, 194, 82, 119) : const Color.fromARGB(221, 198, 129, 157),
      ),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: isRec ? const Color.fromARGB(255, 202, 88, 117) : const Color.fromARGB(96, 98, 45, 45)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        backgroundColor: Colors.white,
      ),
    );
  }

  Widget _buildLogList() {
    return Consumer<RecordingProvider>(
      builder: (context, provider, _) {
        final logs = provider.logs;

        if (logs.isEmpty) return const SizedBox.shrink();

        return ListView.builder(
          itemCount: logs.length,
          itemBuilder: (context, index) {
            final log = logs[index];
            final isPlaying = _playingPath == log.filePath;

            return Container(
              color: log.isHighIntensity ? Colors.red.shade100 : null,
              child: ListTile(
                title: Text(
                  log.fileName,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: log.isHighIntensity ? const Color.fromARGB(255, 183, 28, 72) : null,
                  ),
                ),
                subtitle: Text(
                  '(${log.latitude.toStringAsFixed(7)}, ${log.longitude.toStringAsFixed(7)})\n'
                  'Motion intensity: ${log.avgMotionIntensity.toStringAsFixed(5)}',
                  style: TextStyle(
                    color: log.isHighIntensity ? const Color.fromARGB(255, 181, 57, 88) : null,
                  ),
                ),
                isThreeLine: true,
                trailing: IconButton(
                  icon: Icon(
                    isPlaying ? Icons.stop : Icons.play_arrow,
                    color: log.isHighIntensity
                        ? const Color.fromARGB(255, 192, 86, 109)
                        : Colors.black87,
                  ),
                  onPressed: _isRecording
                      ? null
                      : () => _playRecording(log.filePath),
                ),
              ),
            );
          },
        );
      },
    );
  }
}