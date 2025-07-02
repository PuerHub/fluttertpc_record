> Template version: v0.0.2

<p align="center">
  <h1 align="center"> <code>record</code></h1>
</p>

This project is based on [record](https://pub.dev/packages/record).

## 1. Installation and Usage

### 1.1 Installation

Go to the project directory and add the following dependencies in pubspec.yaml

<!-- tabs:start -->

#### pubspec.yaml

```yaml
...

dependencies:
  record:
    git: 
      url: https://gitcode.com/openharmony-sig/fluttertpc_record.git
      path: record
...
```

Execute Command

```bash
flutter pub get
```

<!-- tabs:end -->

### 1.2 Usage

For use cases [record/example](/record/example/lib/main.dart).

## 2. Constraints

### 2.1 Compatibility

This document is verified based on the following versions:

1. Flutter: 3.7.12-ohos-1.1.3; SDK: 5.0.0(12); IDE: DevEco Studio: 5.1.0.828; ROM: 5.1.0.130 SP8;
2. Flutter: 3.22.1-ohos-1.0.3; SDK: 5.0.0(12); IDE: DevEco Studio: 5.1.0.828; ROM: 5.1.0.130 SP8;


## 3. API

> [!TIP] If the value of **ohos Support** is **yes**, it means that the ohos platform supports this property; **no** means the opposite; **partially** means some capabilities of this property are supported. The usage method is the same on different platforms and the effect is the same as that of iOS or Android.

| Name                 | Description                                                      | Type     | Input                                       | Output                    | ohos Support |
|----------------------|------------------------------------------------------------------|----------|---------------------------------------------|---------------------------|--------------|
| start                | Starts new recording session                                     | function | RecordConfig config, {required String path} | Future<void>              | yes          |
| startStream          | Same as [start] with output stream instead of a path             | function | RecordConfig config                         | Future<Stream<Uint8List>> | yes          |
| stop                 | Stops recording session and release internal recorder resource   | function | /                                           | Future<String?>           | yes          |
| pause                | Pauses recording session                                         | function | /                                           | Future<void>              | yes          |
| resume               | Resumes recording session after [pause]                          | function | /                                           | Future<void>              | yes          |
| isRecording          | Checks if there's valid recording session                        | function | /                                           | Future<void>              | yes          |
| isPaused             | Checks if recording session is paused                            | function | /                                           | Future<void>              | yes          |
| hasPermission        | Checks and requests for audio record permission                  | function | /                                           | Future<void>              | yes          |
| listInputDevices     | Lists capture/input devices available on the platform            | function | /                                           | Future<List<InputDevice>> | yes          |
| getAmplitude         | Gets current average & max amplitudes (dBFS)                     | function | /                                           | Future<Amplitude>         | yes          |
| isEncoderSupported   | Checks if the given encoder is supported on the current platform | function | AudioEncoder encoder                        | Future<bool>              | yes          |
| dispose              | Dispose the recorder                                             | function | /                                           | Future<void>              | yes          |
| onStateChanged       | Listen to recorder states [RecordState]                          | function | /                                           | Stream<RecordState>       | yes          |
| onAmplitudeChanged   | Request for amplitude at given [interval]                        | function | Duration interval                           | Stream<Amplitude>         | yes          |
| convertBytesToInt16  | Utility method to get PCM data as signed 16 bits integers        | function | Uint8List bytes                             | List<int>                 | yes          |


## 4. Properties

> [!TIP] If the value of **ohos Support** is **yes**, it means that the ohos platform supports this property; **no** means the opposite; **partially** means some capabilities of this property are supported. The usage method is the same on different platforms and the effect is the same as that of iOS or Android.

### RecordConfig

| Name          | Description                                                                   | Type         | ohos Support |
|---------------|-------------------------------------------------------------------------------|--------------|--------------|
| encoder       | The audio encoder to be used for recording                                    | AudioEncoder | yes          |
| bitRate       | The audio encoding bit rate in bits per second                                | int          | yes          |
| sampleRate    | The sample rate for audio in samples per second                               | int          | yes          |
| numChannels   | The numbers of channels for the recording                                     | int          | yes          |
| device        | The device to be used for recording. If null, default device will be selected | InputDevice? | no           |
| autoGain      | The recorder will try to auto adjust recording volume in a limited range      | bool         | no           |
| echoCancel    | The recorder will try to reduce echo                                          | bool         | no           |
| noiseSuppress | The recorder will try to negates the input noise                              | bool         | no           |


### AudioEncoder

| Name       | Description                                         | Type  | ohos Support |
|------------|-----------------------------------------------------|-------|--------------|
| aacLc      | MPEG-4 AAC Low complexity                           | enum  | yes          |
| aacEld     | MPEG-4 AAC Enhanced Low Delay                       | enum  | yes          |
| aacHe      | MPEG-4 High Efficiency AAC (Version 2 if available) | enum  | yes          |
| amrNb      | The AMR (Adaptive Multi-Rate) narrow band speech    | enum  | no          |
| amrWb      | The AMR (Adaptive Multi-Rate) wide band speech      | enum  | no          |
| opus       | Will output to MPEG_4 format container              | enum  | no          |
| flac       | Free Lossless Audio Codec                           | enum  | no          |
| wav        | Waveform Audio (pcm16bit with headers)              | enum  | no          |
| pcm16bits  | Linear PCM 16 bit per sample                        | enum  | no          |


## 5. Known Issues


## 6. Others


## 7. License

This project is licensed under [BSD-3-Clause](record/LICENSE).
