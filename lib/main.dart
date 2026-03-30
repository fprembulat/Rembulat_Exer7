import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'provider/recording_provider.dart';
import 'screen/home.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => RecordingProvider(),
      child: MaterialApp(
        title: 'Ambience Logger',
        theme: ThemeData(primarySwatch: Colors.pink, useMaterial3: false),
        home: const HomeScreen(),
      ),
    );
  }
}