import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

mixin AudioRecorderMixin {
  Completer<void>? _streamWriteCompleter;

  Future<String?> recordFile(
      AudioRecorder recorder, RecordConfig config) async {
    final path = await _getPath(config.encoder);

    await recorder.start(config, path: path);

    return path;
  }

  Future<String?> recordStream(
      AudioRecorder recorder, RecordConfig config) async {
    final path = await _getPath(config.encoder);
    final file = File(path);
    if (file.existsSync()) {
      file.deleteSync();
    }

    final raf = file.openSync(mode: FileMode.write);
    var streamBytesLength = 0;

    if (config.encoder == AudioEncoder.wav) {
      raf.writeFromSync(
        _buildWavHeader(
          dataLength: 0,
          sampleRate: config.sampleRate,
          channels: config.numChannels,
        ),
      );
    }

    _streamWriteCompleter = Completer<void>();

    final stream = await recorder.startStream(config);

    stream.listen(
      (data) {
        // ignore: avoid_print
        print(
          recorder.convertBytesToInt16(Uint8List.fromList(data)),
        );
        raf.writeFromSync(data);
        streamBytesLength += data.length;
      },
      onError: (Object error, StackTrace stackTrace) {
        if (rafExists(raf)) {
          raf.closeSync();
        }
        if (!(_streamWriteCompleter?.isCompleted ?? true)) {
          _streamWriteCompleter?.completeError(error, stackTrace);
        }
      },
      // ignore: avoid_print
      onDone: () {
        if (config.encoder == AudioEncoder.wav) {
          raf.setPositionSync(0);
          raf.writeFromSync(
            _buildWavHeader(
              dataLength: streamBytesLength,
              sampleRate: config.sampleRate,
              channels: config.numChannels,
            ),
          );
        }

        raf.closeSync();

        if (!(_streamWriteCompleter?.isCompleted ?? true)) {
          _streamWriteCompleter?.complete();
        }
        print('End of stream');
      },
    );

    return path;
  }

  Future<void> waitForRecordStreamSaved() async {
    await _streamWriteCompleter?.future;
  }

  void downloadWebData(String path) {}

  Future<String> _getPath(AudioEncoder encoder) async {
    final extension = encoder == AudioEncoder.wav ? 'wav' : 'm4a';

    Directory storageDirectory = await getApplicationDocumentsDirectory();
    String sdPath = storageDirectory.path + "/record";
    var d = Directory(sdPath);
    if (!d.existsSync()) {
      d.createSync(recursive: true);
    }
    return sdPath +
        "/audio_${DateTime.now().millisecondsSinceEpoch}.$extension";
  }

  Uint8List _buildWavHeader({
    required int dataLength,
    required int sampleRate,
    required int channels,
  }) {
    const bitsPerSample = 16;
    final byteRate = sampleRate * channels * bitsPerSample ~/ 8;
    final blockAlign = channels * bitsPerSample ~/ 8;
    final totalLength = 36 + dataLength;

    final bytes = ByteData(44);

    bytes.setUint8(0, 0x52); // R
    bytes.setUint8(1, 0x49); // I
    bytes.setUint8(2, 0x46); // F
    bytes.setUint8(3, 0x46); // F
    bytes.setUint32(4, totalLength, Endian.little);
    bytes.setUint8(8, 0x57); // W
    bytes.setUint8(9, 0x41); // A
    bytes.setUint8(10, 0x56); // V
    bytes.setUint8(11, 0x45); // E
    bytes.setUint8(12, 0x66); // f
    bytes.setUint8(13, 0x6d); // m
    bytes.setUint8(14, 0x74); // t
    bytes.setUint8(15, 0x20); // ' '
    bytes.setUint32(16, 16, Endian.little); // PCM fmt chunk size
    bytes.setUint16(20, 1, Endian.little); // PCM format
    bytes.setUint16(22, channels, Endian.little);
    bytes.setUint32(24, sampleRate, Endian.little);
    bytes.setUint32(28, byteRate, Endian.little);
    bytes.setUint16(32, blockAlign, Endian.little);
    bytes.setUint16(34, bitsPerSample, Endian.little);
    bytes.setUint8(36, 0x64); // d
    bytes.setUint8(37, 0x61); // a
    bytes.setUint8(38, 0x74); // t
    bytes.setUint8(39, 0x61); // a
    bytes.setUint32(40, dataLength, Endian.little);

    return bytes.buffer.asUint8List();
  }

  bool rafExists(RandomAccessFile raf) {
    try {
      raf.positionSync();
      return true;
    } catch (_) {
      return false;
    }
  }
}
