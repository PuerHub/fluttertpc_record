import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:record_example/audio_player.dart';
import 'package:record_example/audio_recorder.dart';

void main() => runApp(const MyApp());

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  bool showPlayer = false;
  String? audioPath;
  bool useStream = false;

  @override
  void initState() {
    showPlayer = false;
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ChoiceChip(
                        label: const Text('start(path)'),
                        selected: !useStream,
                        onSelected: (_) => setState(() => useStream = false),
                      ),
                      const SizedBox(width: 12),
                      ChoiceChip(
                        label: const Text('startStream()'),
                        selected: useStream,
                        onSelected: (_) => setState(() => useStream = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    useStream
                        ? '当前演示：recorder.startStream(config)'
                        : '当前演示：recorder.start(config, path: ...) ',
                  ),
                  const SizedBox(height: 24),
                  showPlayer
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 25),
                          child: AudioPlayer(
                            source: audioPath!,
                            onDelete: () {
                              if (!kIsWeb && audioPath != null) {
                                try {
                                  File(audioPath!).deleteSync();
                                } catch (_) {
                                  // Ignored
                                }
                              }

                              setState(() => audioPath = null);
                              setState(() => showPlayer = false);
                            },
                          ),
                        )
                      : Recorder(
                          useStream: useStream,
                          onStop: (path) {
                            if (kDebugMode) print('Recorded file path: $path');
                            setState(() {
                              audioPath = path;
                              showPlayer = true;
                            });
                          },
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
