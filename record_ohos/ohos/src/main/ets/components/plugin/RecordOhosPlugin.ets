/*
 * Copyright (C) 2024 Huawei Device Co., Ltd.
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
import {
  AbilityAware,
  AbilityPluginBinding,
  FlutterPlugin,
  FlutterPluginBinding,
  MethodChannel,
} from '@ohos/flutter_ohos';
import { MethodCallHandlerImpl } from './MethodCallHandlerImpl';
import PermissionManager from '../permission/PermissionManager'

export default class RecordOhosPlugin implements FlutterPlugin, AbilityAware {
  private readonly TAG: string = 'RecordOhosPlugin';
  private readonly MESSAGES_CHANNEL = 'com.llfbandit.record/messages';
  private channel: MethodChannel | null = null;
  private permissionManager: PermissionManager;
  private abilityBinding: AbilityPluginBinding | null = null;

  constructor() {
    this.permissionManager = new PermissionManager();
  }

  getUniqueClassName(): string {
    return "RecordOhosPlugin"
  }

  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.channel = new MethodChannel(binding.getBinaryMessenger(), this.MESSAGES_CHANNEL);
    let methodCallHandlerImpl: MethodCallHandlerImpl =
      new MethodCallHandlerImpl(binding.getBinaryMessenger(), this.permissionManager);
    this.channel.setMethodCallHandler(methodCallHandlerImpl);
  }

  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    if (this.channel != null) {
      this.channel.setMethodCallHandler(null)
      this.channel = null;
    }
  }

  onAttachedToAbility(binding: AbilityPluginBinding): void {
    this.abilityBinding = binding;
    this.permissionManager.setUIAbility(this.abilityBinding.getAbility());
  }

  onDetachedFromAbility(): void {
    this.permissionManager.setUIAbility(null);
  }
}