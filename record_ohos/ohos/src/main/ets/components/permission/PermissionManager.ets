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

import bundleManager from '@ohos.bundle.bundleManager';
import abilityAccessCtrl, { Permissions } from '@ohos.abilityAccessCtrl';
import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { MethodResult } from '@ohos/flutter_ohos';

const TAG = 'PermissionManager'

export default class PermissionManager {
  private ability: UIAbility | null = null;
  private atManager: abilityAccessCtrl.AtManager;
  private permissions: Array<Permissions> = ['ohos.permission.MICROPHONE'];

  constructor() {
    this.atManager = abilityAccessCtrl.createAtManager();
  }

  setUIAbility(ability: UIAbility | null) {
    this.ability = ability;
  }

  getFilesDir(): string | null {
    return this.ability?.context?.filesDir ?? null;
  }

  async checkPermission() {
    try {
      let grantStatus = this.isPermissionGranted();
      if (grantStatus !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
        await this.requestNecessaryPermissions(this.permissions);
      }
    } catch (err) {
      console.error(TAG + ` checkAccessToken failed, code is ${err.code}, message is ${err.message}`);
    }
  }

  /**
   * 申请录音授权
   * @param permissions
   */
  async requestNecessaryPermissions(permissions: Array<Permissions>, result?: MethodResult): Promise<void> {
    if (this.ability == null) {
      result?.success(false);
      return;
    }

    await this.atManager.requestPermissionsFromUser(this.ability.context, permissions).then((data) => {
      let permissionName: Array<string> = data.permissions;
      let grantStatus: Array<number> = data.authResults;
      let length: number = grantStatus.length;
      for (let i = 0; i < length; i++) {
        // 仅当麦克风被授权才返回true
        if (permissionName[i] == permissions[0]) {
          result?.success(grantStatus[i] === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED);
        } else {
          return;
        }
      }
    }).catch((err: Error) => {
      console.error(TAG + ` requestPermissionsFromUser failed, code is ${err.name}, message is ${err.message}`);
    });
  }

  hasPermission(result: MethodResult) {
    if (this.ability == null) {
      result.success(false);
      return;
    }
    let grantStatus = this.isPermissionGranted();
    if (grantStatus !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
      this.requestNecessaryPermissions(this.permissions, result)
    } else {
      result.success(true);
    }
  }

  isPermissionGranted(): abilityAccessCtrl.GrantStatus | null {
    let grantStatus: abilityAccessCtrl.GrantStatus | null = null;
    let tokenId: number;
    try {
      let bundleInfo: bundleManager.BundleInfo =
        bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      let appInfo: bundleManager.ApplicationInfo = bundleInfo.appInfo;
      tokenId = appInfo.accessTokenId;
      grantStatus = this.atManager.checkAccessTokenSync(tokenId, this.permissions[0]);
    } catch (err) {
      console.error(TAG + ` getBundleInfoForSelf failed, code is ${err.code}, message is ${err.message}`);
    }
    return grantStatus;
  }
}


