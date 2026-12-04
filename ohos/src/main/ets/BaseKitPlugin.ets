import { bundleManager, common, Want, wantConstant } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { call as phone, sms } from '@kit.TelephonyKit';
import AbilityAware from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/ability/AbilityAware';
import { AbilityPluginBinding } from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/ability/AbilityPluginBinding';
import { FlutterPlugin, FlutterPluginBinding } from '@ohos/flutter_ohos/src/main/ets/embedding/engine/plugins/FlutterPlugin';
import MethodCall from '@ohos/flutter_ohos/src/main/ets/plugin/common/MethodCall';
import MethodChannel, { MethodCallHandler, MethodResult } from '@ohos/flutter_ohos/src/main/ets/plugin/common/MethodChannel';
import { Browser, BrowserOptions } from './Browser';
import { fromArkValue, toArkValue } from './PreferenceValue';

const namespace = 'com.abandoft.base_kit';
const storageTypes = ['music', 'podcasts', 'ringtones', 'alarms', 'notifications', 'pictures', 'movies', 'downloads', 'dcim', 'documents'];

function directory(context: common.Context, kind: string, type: string | null): string | null {
  let path = context.filesDir;
  switch (kind) {
    case 'cache': case 'temporary': case 'externalCache': return context.cacheDir;
    case 'support': case 'externalRoot': return path;
    case 'documents': path += '/flutter'; break;
    case 'downloads': path += '/downloads'; break;
    case 'external':
      if (!type) return path;
      if (!storageTypes.includes(type)) throw new Error('Unknown storage directory');
      path += '/' + type;
      break;
    default: return null;
  }
  if (!fileIo.accessSync(path)) fileIo.mkdirSync(path, true);
  return path;
}

function schemeOf(url: string): string { return url.split(':', 1)[0].toLowerCase(); }

function canLaunch(url: string): boolean {
  if (!url.includes(':')) return false;
  switch (schemeOf(url)) {
    case 'http': case 'https': case 'mailto': case 'file': case 'store': return true;
    case 'tel': return phone.hasVoiceCapability();
    case 'sms': return sms.hasSmsCapability();
    default:
      try { return bundleManager.canOpenLink(url); } catch (_) { return false; }
  }
}

async function external(context: common.UIAbilityContext, url: string, nonBrowser: boolean): Promise<boolean> {
  try {
    const scheme = schemeOf(url);
    if (scheme === 'http' || scheme === 'https') {
      await context.openLink(url, { appLinkingOnly: nonBrowser });
    } else if (scheme === 'tel') {
      await phone.makeCall(decodeURIComponent(url.substring(url.indexOf(':') + 1)));
    } else {
      let want: Want = { uri: url };
      switch (scheme) {
        case 'sms': want.bundleName = 'com.ohos.mms'; want.action = 'ohos.want.action.viewData'; break;
        case 'mailto': want.action = 'ohos.want.action.sendToData'; break;
        case 'store':
          if (!url.startsWith('store://enterprise')) want.action = 'ohos.want.action.appdetail';
          break;
        case 'file':
          if (url.startsWith('file:///')) want.uri = fileUri.getUriFromPath(decodeURIComponent(url.substring(7)));
          want.flags = wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION;
          want.action = 'ohos.want.action.viewData';
          break;
      }
      await context.startAbility(want);
    }
    return true;
  } catch (_) { return false; }
}

export default class BaseKitPlugin implements FlutterPlugin, AbilityAware, MethodCallHandler {
  private channel?: MethodChannel;
  private context?: common.Context;
  private ability?: common.UIAbilityContext;
  private browser = new Browser();

  getUniqueClassName(): string { return namespace; }
  onAttachedToEngine(binding: FlutterPluginBinding): void {
    this.context = binding.getApplicationContext();
    this.channel = new MethodChannel(binding.getBinaryMessenger(), namespace);
    this.channel.setMethodCallHandler(this);
  }
  onDetachedFromEngine(binding: FlutterPluginBinding): void {
    this.channel?.setMethodCallHandler(null);
    this.context = undefined;
    this.onDetachedFromAbility();
  }
  onAttachedToAbility(binding: AbilityPluginBinding): void { this.ability = binding.getAbility().context; }
  onDetachedFromAbility(): void { this.ability = undefined; this.browser.close().catch(() => {}); }

  onMethodCall(call: MethodCall, result: MethodResult): void {
    this.handle(call, result).catch((error: Error) => result.error('base_kit', error.message, null));
  }

  private async handle(call: MethodCall, result: MethodResult): Promise<void> {
    if (!this.context) throw new Error('Flutter engine is detached');
    const mode = call.argument('mode') as string;
    switch (call.method) {
      case 'paths': {
        const path = directory(this.context, call.argument('kind') as string, call.argument('type') as string | null);
        if (path === null) result.error('unsupported', 'Directory unavailable on HarmonyOS', null);
        else result.success([path]);
        return;
      }
      case 'preferences.write': case 'preferences.read': case 'preferences.clear': {
        const name = call.argument('storeName') as string | null;
        const store = preferences.getPreferencesSync(this.context, { name: name ?? namespace });
        if (call.method === 'preferences.write') {
          store.putSync(call.argument('key') as string, toArkValue(call.argument('value') as string));
        } else {
          const keys = call.argument('keys') as string[] | null;
          const prefix = call.argument('keyPrefix') as string | null;
          const selected = keys ?? Object.keys(store.getAllSync()).filter((key: string) => key.startsWith(prefix ?? ''));
          if (call.method === 'preferences.read') {
            const values = new Map<string, string>();
            for (const key of selected) {
              if (!store.hasSync(key)) continue;
              const value = fromArkValue(store.getSync(key, ''));
              if (value !== undefined) values.set(key, value);
            }
            result.success(values);
            return;
          }
          for (const key of selected) store.deleteSync(key);
        }
        await store.flush();
        result.success(null);
        return;
      }
      case 'supportsMode': result.success(mode !== 'inAppBrowserView'); return;
      case 'supportsClose': result.success(mode === 'inAppWebView'); return;
      case 'canLaunch': result.success(canLaunch(call.argument('url') as string)); return;
      case 'closeWebView': await this.browser.close(); result.success(null); return;
      case 'launch': {
        if (!this.ability) { result.error('no_ability', 'A foreground UIAbility is required', null); return; }
        const url = call.argument('url') as string;
        const isWeb = ['http', 'https'].includes(schemeOf(url));
        if (isWeb && ['platformDefault', 'inAppWebView', 'inAppBrowserView'].includes(mode)) {
          await this.browser.open(this.ability, new BrowserOptions(url, call.argument('javaScript') as boolean,
            call.argument('domStorage') as boolean, call.argument('showTitle') as boolean, call.argument('headers') as Map<string, string>));
          result.success(true);
        } else {
          result.success(await external(this.ability, url, mode === 'externalNonBrowserApplication'));
        }
        return;
      }
      default: result.notImplemented();
    }
  }
}
