import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'package:record/record.dart';

mixin AudioRecorderMixin {
  Future<String?> recordFile(
      AudioRecorder recorder, RecordConfig config) async {
    await recorder.start(config, path: '');
    return null;
  }

  Future<String?> recordStream(
      AudioRecorder recorder, RecordConfig config) async {
    final bytes = <int>[];
    final stream = await recorder.startStream(config);

    stream.listen(
      (data) => bytes.addAll(data),
      onDone: () => downloadWebData(
        web.URL.createObjectURL(
          web.Blob(<JSUint8Array>[Uint8List.fromList(bytes).toJS].toJS),
        ),
      ),
    );
    return null;
  }

  Future<void> waitForRecordStreamSaved() async {}

  void downloadWebData(String path) {
    // Simple download code for web testing
    final anchor = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = path
      ..style.display = 'none'
      ..download = 'audio.wav';
    web.document.body!.appendChild(anchor);
    anchor.click();
    web.document.body!.removeChild(anchor);
  }
}
