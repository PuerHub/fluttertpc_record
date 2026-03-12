/*
 * Copyright (C) 2025 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */
import { BusinessError } from '@kit.BasicServicesKit';
import fs from '@ohos.file.fs';
import { RecordConfig } from './RecordConfig';
import { AudioEncoder } from './AudioEncoder';

import { RecordState } from './RecordState';
import { IRecorder } from './IRecorder';
import { RecorderStateStreamHandler } from './RecorderStateStreamHandler';
import { RecorderRecordStreamHandler } from './RecorderRecordStreamHandler';
import { media } from '@kit.MediaKit';
import { BackgroundTaskManagerUtil } from './BackgroundTaskManager';
import { audio } from '@kit.AudioKit';

export class MediaRecorder implements IRecorder {
  private readonly TAG = 'MediaRecorder';
  private file: fs.File | null = null;
  private mAvRecorder: media.AVRecorder | null = null;
  private fileMediaPath: string = '';
  private fileConfigPath: string = '';
  private mMaxAmplitudeCur: number = -160.0;
  private mMaxAmplitude: number = -160.0
  isRecording: boolean = false;
  isPaused: boolean = false;
  private recorderStateStreamHandler: RecorderStateStreamHandler | null = null;
  private backgroundTaskManager: BackgroundTaskManagerUtil;
  private recorderRecordStreamHandler: RecorderRecordStreamHandler | null = null;
  private audioCapturer: audio.AudioCapturer | null = null;
  private readLoopRunning: boolean = false;
  private audioInterrupted: boolean = false;
  private muteWhenInterruptedEnabled: boolean = false;
  private readonly STREAM_BUFFER_SIZE: number = 4096;

  constructor(recorderStateStreamHandler: RecorderStateStreamHandler,
    recorderRecordStreamHandler: RecorderRecordStreamHandler) {
    this.recorderStateStreamHandler = recorderStateStreamHandler;
    this.recorderRecordStreamHandler = recorderRecordStreamHandler;
    this.backgroundTaskManager = BackgroundTaskManagerUtil.getInstance();
  }

  getAmplitude(): Array<number> {
    if (this.audioCapturer != null || this.readLoopRunning) {
      return [this.mMaxAmplitudeCur, this.mMaxAmplitude];
    }

    if (this.mAvRecorder != null && this.mAvRecorder != undefined) {
      this.mAvRecorder.getAudioCapturerMaxAmplitude().then((maxAmplitude: number) => {
        const currentDb = this.toDbfsFromLinear(maxAmplitude);
        this.mMaxAmplitudeCur = currentDb;
        if (currentDb > this.mMaxAmplitude) {
          this.mMaxAmplitude = currentDb;
        }
      }).catch((error: Error) => {
        console.error(this.TAG + ` getAudioCapturerMaxAmplitude failed: ${error.message}`);
      });
      return [this.mMaxAmplitudeCur, this.mMaxAmplitude];
    } else {
      return [-160.0, -160.0];
    }
  }

  private createRecorder(config: RecordConfig): void {
    media.createAVRecorder((error: BusinessError, recorder: media.AVRecorder) => {
      if (recorder != null) {
        this.mAvRecorder = recorder;
        this.realStartRecording(config);
      } else {
        console.error(this.TAG + `Failed to create AVRecorder, error message:${error.message}`);
      }
    });
  }

  start(config: RecordConfig): void {
    this.stopRecording();

    if (config.isStream) {
      this.startStreamCapture(config);
      return;
    }

    if (this.mAvRecorder == null || this.mAvRecorder == undefined) {
      this.createRecorder(config);
    } else {
      this.realStartRecording(config);
    }
    if (config.enableBackgroundRecording) {
      this.requestBackgroundAudioTask();
    }
  }

  private async requestBackgroundAudioTask(): Promise<void> {
    try {
      const result = await this.backgroundTaskManager.requestBackgroundTask();
      if (result) {
        console.info(`${this.TAG}: Background audio task started successfully.`);
      } else {
        console.warn(`${this.TAG}: Failed to start background audio task.`);
      }
    } catch (error) {
      console.error(`${this.TAG}: Error requesting background audio task: ${JSON.stringify(error)}`);
    }
  }

  private startStreamCapture(config: RecordConfig): void {
    this.mMaxAmplitudeCur = -160.0;
    this.mMaxAmplitude = -160.0;

    this.createAudioCapturer(config).then(() => {
      this.startAudioCapturerReadLoop();
      this.updateState(RecordState.RECORD);
    }).catch((error: Error) => {
      console.error(this.TAG + ` startStreamCapture failed: ${error.message}`);
      this.updateState(RecordState.STOP);
    });
  }

  private async createAudioCapturer(config: RecordConfig): Promise<void> {
    this.fileConfigPath = config.path;

    const streamInfo: audio.AudioStreamInfo = {
      samplingRate: this.getSampleRate(config.sampleRate),
      channels: this.getChannel(config.numChannels),
      sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
      encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW,
    };

    const capturerInfo: audio.AudioCapturerInfo = {
      source: audio.SourceType.SOURCE_TYPE_MIC,
      capturerFlags: 0,
    };

    const capturerOptions: audio.AudioCapturerOptions = {
      streamInfo: streamInfo,
      capturerInfo: capturerInfo,
    };

    this.audioCapturer = await audio.createAudioCapturer(capturerOptions);

    // 尝试启用静音打断模式（API 20+）：被打断时只静音而不停止采集，恢复后自动带音量
    // 低于 API 20 的设备会走 catch 降级到传统打断重启逻辑
    try {
      await this.audioCapturer.setWillMuteWhenInterrupted(true);
      this.muteWhenInterruptedEnabled = true;
      console.info(`${this.TAG} ✅ setWillMuteWhenInterrupted enabled`);
    } catch (e) {
      this.muteWhenInterruptedEnabled = false;
      console.warn(`${this.TAG} setWillMuteWhenInterrupted not supported, using fallback: ${(e as Error).message}`);
    }

    // 注册音频打断监听，处理其他应用（如视频通话）抢占麦克风的情况
    this.audioCapturer.on('audioInterrupt', (interruptEvent: audio.InterruptEvent) => {
      console.info(`${this.TAG} audioInterrupt: eventType=${interruptEvent.eventType}, `
        + `forceType=${interruptEvent.forceType}, hintType=${interruptEvent.hintType}`);

      if (interruptEvent.eventType === audio.InterruptType.INTERRUPT_TYPE_BEGIN) {
        this.audioInterrupted = true;
        if (!this.muteWhenInterruptedEnabled
          && interruptEvent.forceType === audio.InterruptForceType.INTERRUPT_FORCE) {
          // 静音打断未启用时，系统强制停止采集，readLoop 会因 read() 失败而退出
          console.warn(`${this.TAG} ⚠️ AudioCapturer forcibly interrupted by system`);
          this.readLoopRunning = false;
        }
      } else if (interruptEvent.eventType === audio.InterruptType.INTERRUPT_TYPE_END) {
        console.info(`${this.TAG} Audio interruption ended`);
        this.audioInterrupted = false;
        if (!this.muteWhenInterruptedEnabled) {
          // 静音打断未启用时，需要手动重启 AudioCapturer
          this.restartCapturerAfterInterrupt();
        }
        // 静音打断模式下无需任何操作，AudioCapturer 会自动恢复正常音量
      }
    });

    await this.audioCapturer.start();
  }

  private async restartCapturerAfterInterrupt(): Promise<void> {
    if (this.audioCapturer == null) {
      console.warn(`${this.TAG} Cannot restart: AudioCapturer is null`);
      return;
    }
    try {
      await this.audioCapturer.start();
      this.startAudioCapturerReadLoop();
      console.info(`${this.TAG} ✅ AudioCapturer recovered after interrupt`);
    } catch (e) {
      console.error(`${this.TAG} ❌ Failed to recover AudioCapturer: ${(e as Error).message}`);
    }
  }

  private startAudioCapturerReadLoop(): void {
    if (this.audioCapturer == null) {
      return;
    }

    this.readLoopRunning = true;
    this.readAudioCapturer();
  }

  private async readAudioCapturer(): Promise<void> {
    while (this.readLoopRunning && this.audioCapturer != null) {
      try {
        const audioBuffer = await this.audioCapturer.read(this.STREAM_BUFFER_SIZE, true);
        if (audioBuffer.byteLength > 0) {
          const data = new Uint8Array(audioBuffer);
          this.updateAmplitudeFromPcm(data);
          this.recorderRecordStreamHandler?.sendRecordChunkEvent(data);
        }
      } catch (error) {
        const err = error as Error;
        console.error(this.TAG + ` readAudioCapturer failed: ${err.message}`);
        this.readLoopRunning = false;
      }
    }
  }

  private realStartRecording(config: RecordConfig): void {
    let avRecorderProfile: media.AVRecorderProfile = {
      audioBitrate: config.bitRate,
      audioChannels: config.numChannels,
      audioCodec: this.getEncoder(config.encoder),
      audioSampleRate: config.sampleRate,
      fileFormat: this.getFormat(config.encoder)
    };
    this.fileConfigPath = config.path;
    this.fileMediaPath = 'fd://' + this.getFileFD(config.path);
    let avRecorderConfig: media.AVRecorderConfig = {
      audioSourceType: media.AudioSourceType.AUDIO_SOURCE_TYPE_MIC,
      profile: avRecorderProfile,
      url: this.fileMediaPath
    }
    console.info(this.TAG + ' zcyRecordTag _ets realStartRecording  filePath: ' + config.path);
    if (this.mAvRecorder != null && this.mAvRecorder != undefined) {
      this.mAvRecorder.prepare(avRecorderConfig, (err: BusinessError) => {
        if (err) {
          console.error(this.TAG + 'Failed to prepare and error is ' + err.message);
        } else {
          this.startRecordAfterPrepare();
        }
      })
    }
  }

  startRecordAfterPrepare(): void {
    this.mAvRecorder!.start((err: BusinessError) => {
      if (err) {
        console.error(this.TAG + 'Failed to start AVRecorder and error is ' + err.message);
      } else {
        this.updateState(RecordState.RECORD);
      }
    });
  }

  async stop(callback?: (path: string) => void): Promise<void> {
    if (this.audioCapturer != null) {
      await this.stopAudioCapturer();
      this.updateState(RecordState.STOP);
    }

    if (this.mAvRecorder != null) {
      if (this.mAvRecorder.state === 'started' || this.mAvRecorder.state === 'paused') {
        await this.mAvRecorder.stop();
      }
      await this.mAvRecorder.reset();
      await this.mAvRecorder.release();
      this.mAvRecorder = null;
      if (this.file != null) {
        fs.closeSync(this.file);
        this.file = null;
      }
      this.updateState(RecordState.STOP);
    }
    await this.stopBackgroundTask();
    if (callback) {
      callback(this.fileConfigPath);
    }
  }

  private async stopBackgroundTask(): Promise<void> {
    try {
      const result = await this.backgroundTaskManager.stopBackgroundTask();
      if (result) {
        console.info(`${this.TAG}: Background audio task stopped successfully.`);
      } else {
        console.warn(`${this.TAG}: Failed to stop background audio task.`);
      }
    } catch (error) {
      console.error(`${this.TAG}: Error stopping background audio task: ${JSON.stringify(error)}`);
    }
  }

  cancel() {
    this.stopRecording();
  }

  async pause(): Promise<void> {
    if (this.audioCapturer != null) {
      this.readLoopRunning = false;
      await this.audioCapturer.stop();
      this.updateState(RecordState.PAUSE);
      return;
    }

    if (this.mAvRecorder != null && this.mAvRecorder.state === 'started') {
      await this.mAvRecorder.pause();
      this.updateState(RecordState.PAUSE);
    }
  }

  async resume(): Promise<void> {
    if (this.audioCapturer != null) {
      await this.audioCapturer.start();
      this.startAudioCapturerReadLoop();
      this.updateState(RecordState.RECORD);
      return;
    }

    if (this.mAvRecorder != null && this.mAvRecorder.state === 'paused') {
      await this.mAvRecorder.resume();
      this.updateState(RecordState.RECORD);
    }
  }

  dispose() {
    this.stopRecording();
  }

  async stopRecording(): Promise<void> {
    if (this.audioCapturer != null) {
      try {
        await this.stopAudioCapturer();
      } catch (e) {
        console.error("stopAudioCapturer", e);
      }
    }

    if (this.mAvRecorder != null) {
      try {
        if (this.mAvRecorder.state === 'started' || this.mAvRecorder.state === 'paused' || this.isRecording ||
        this.isPaused) {
          this.mAvRecorder.stop()
        }
        await this.mAvRecorder.reset();
        await this.mAvRecorder.release();
        this.mAvRecorder = null;
        if (this.file != null) {
          fs.closeSync(this.file);
          this.file = null;
        }
      } catch (e) {
        console.error("stopRecording", e);
      }
    }
    await this.stopBackgroundTask();
    this.updateState(RecordState.STOP)
    this.mMaxAmplitude = -160.0
    this.mMaxAmplitudeCur = -160.0
  }

  private async stopAudioCapturer(): Promise<void> {
    this.readLoopRunning = false;
    this.audioInterrupted = false;
    this.muteWhenInterruptedEnabled = false;

    if (this.audioCapturer == null) {
      return;
    }

    try {
      this.audioCapturer.off('audioInterrupt');
    } catch (e) {
      console.error(this.TAG + ' stopAudioCapturer off audioInterrupt', e);
    }

    try {
      await this.audioCapturer.stop();
    } catch (e) {
      console.error(this.TAG + ' stopAudioCapturer stop', e);
    }

    try {
      await this.audioCapturer.release();
    } catch (e) {
      console.error(this.TAG + ' stopAudioCapturer release', e);
    }

    this.audioCapturer = null;
  }

  updateState(state: RecordState): void {
    switch (state) {
      case RecordState.PAUSE:
        this.isRecording = true
        this.isPaused = true
        this.recorderStateStreamHandler!.sendStateEvent(RecordState.PAUSE)
        break;
      case RecordState.RECORD:
        this.isRecording = true
        this.isPaused = false
        this.recorderStateStreamHandler!.sendStateEvent(RecordState.RECORD)
        break;
      case RecordState.STOP:
        this.isRecording = false
        this.isPaused = false
        this.recorderStateStreamHandler!.sendStateEvent(RecordState.STOP)
        break;
      default:
        break;
    }
  }

  getEncoder(encoder: string): media.CodecMimeType {
    switch (encoder) {
      case AudioEncoder.aacLc:
        return media.CodecMimeType.AUDIO_AAC;
      case AudioEncoder.aacEld:
        return media.CodecMimeType.AUDIO_AAC;
      case AudioEncoder.aacHe:
        return media.CodecMimeType.AUDIO_AAC;
      case AudioEncoder.amrNb:
      case AudioEncoder.amrWb:
        return media.CodecMimeType.AUDIO_AAC;
      case AudioEncoder.opus:
        return media.CodecMimeType.AUDIO_AAC;
      default:
        return media.CodecMimeType.AUDIO_AAC;
    }
  }

  getFormat(encoder: string): media.ContainerFormatType {
    switch (encoder) {
      case AudioEncoder.aacLc:
      case AudioEncoder.aacEld:
      case AudioEncoder.aacHe:
        return media.ContainerFormatType.CFT_MPEG_4A;
      case AudioEncoder.amrNb:
      case AudioEncoder.amrWb:
        return media.ContainerFormatType.CFT_MPEG_4A;
      case AudioEncoder.opus:
        return media.ContainerFormatType.CFT_MPEG_4A;
      default:
        return media.ContainerFormatType.CFT_MPEG_4A
    }
  }

  getFileFD(filePath: string): number {
    this.file = fs.openSync(filePath, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE);
    const fd: number = this.file.fd;
    return fd;
  }

  private getSampleRate(sampleRate: number): audio.AudioSamplingRate {
    switch (sampleRate) {
      case 8000:
        return audio.AudioSamplingRate.SAMPLE_RATE_8000;
      case 16000:
        return audio.AudioSamplingRate.SAMPLE_RATE_16000;
      case 22050:
        return audio.AudioSamplingRate.SAMPLE_RATE_22050;
      case 24000:
        return audio.AudioSamplingRate.SAMPLE_RATE_24000;
      case 32000:
        return audio.AudioSamplingRate.SAMPLE_RATE_32000;
      case 48000:
        return audio.AudioSamplingRate.SAMPLE_RATE_48000;
      default:
        return audio.AudioSamplingRate.SAMPLE_RATE_44100;
    }
  }

  private getChannel(numChannels: number): audio.AudioChannel {
    return numChannels > 1
      ? audio.AudioChannel.CHANNEL_2
      : audio.AudioChannel.CHANNEL_1;
  }

  private updateAmplitudeFromPcm(data: Uint8Array): void {
    if (data.byteLength < 2) {
      return;
    }

    const sampleCount = Math.floor(data.byteLength / 2);
    if (sampleCount <= 0) {
      return;
    }

    const dataView = new DataView(data.buffer, data.byteOffset, data.byteLength);
    let sumSquares = 0.0;
    let peakNormalized = 0.0;

    for (let i = 0; i < sampleCount; i++) {
      const sample = dataView.getInt16(i * 2, true);
      const normalized = Math.abs(sample / 32768.0);
      if (normalized > peakNormalized) {
        peakNormalized = normalized;
      }
      sumSquares += normalized * normalized;
    }

    const rmsNormalized = Math.sqrt(sumSquares / sampleCount);
    const currentDb = this.toDbfs(rmsNormalized);
    const peakDb = this.toDbfs(peakNormalized);

    this.mMaxAmplitudeCur = currentDb;
    if (peakDb > this.mMaxAmplitude) {
      this.mMaxAmplitude = peakDb;
    }
  }

  private toDbfs(value: number): number {
    if (value <= 0.0) {
      return -160.0;
    }

    const db = 20.0 * (Math.log(value) / Math.log(10.0));
    return db < -160.0 ? -160.0 : db;
  }

  private toDbfsFromLinear(value: number): number {
    let normalized = value;

    if (normalized < 0.0) {
      normalized = 0.0;
    }

    if (normalized > 1.0) {
      normalized = normalized / 32768.0;
    }

    return this.toDbfs(normalized);
  }
}