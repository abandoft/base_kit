import { common } from '@kit.AbilityKit';
import { ComponentContent, window } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';

export class BrowserOptions {
  url: string;
  javaScript: boolean;
  domStorage: boolean;
  showTitle: boolean;
  headers: webview.WebHeader[] = [];
  constructor(url: string, javaScript: boolean, domStorage: boolean, showTitle: boolean, headers: Map<string, string>) {
    this.url = url;
    this.javaScript = javaScript;
    this.domStorage = domStorage;
    this.showTitle = showTitle;
    headers.forEach((value: string, key: string) => this.headers.push({ headerKey: key, headerValue: value }));
  }
}

@Component
struct BrowserContent {
  options: BrowserOptions = new BrowserOptions('', true, true, false, new Map<string, string>());
  close: () => void = () => {};
  controller: webview.WebviewController = new webview.WebviewController();
  @State title: string = '';
  build() {
    Column() {
      Row() {
        Text(this.options.showTitle && this.title ? this.title : this.options.url).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('×').onClick(this.close)
      }.width('100%').padding(8)
      Web({ src: '', controller: this.controller })
        .javaScriptAccess(this.options.javaScript)
        .domStorageAccess(this.options.domStorage)
        .fileAccess(false)
        .onControllerAttached(() => this.controller.loadUrl(this.options.url, this.options.headers))
        .onTitleReceive((event) => { if (event) this.title = event.title; })
        .layoutWeight(1).width('100%')
    }.height('100%').width('100%').backgroundColor($r('sys.color.ohos_id_color_background'))
  }
}

class DialogParams {
  options: BrowserOptions;
  close: () => void;
  constructor(options: BrowserOptions, close: () => void) {
    this.options = options;
    this.close = close;
  }
}

@Builder
function browser(params: DialogParams) {
  BrowserContent({ options: params.options, close: params.close })
}

export class Browser {
  private dismiss?: () => Promise<void>;
  private queue: Promise<void> = Promise.resolve();

  private schedule(action: () => Promise<void>): Promise<void> {
    const next = this.queue.then(action);
    this.queue = next.catch(() => {});
    return next;
  }

  open(context: common.UIAbilityContext, options: BrowserOptions): Promise<void> {
    return this.schedule(async () => {
      if (this.dismiss) await this.dismiss();
      const ui = (await window.getLastWindow(context)).getUIContext();
      const prompt = ui.getPromptAction();
      const params = new DialogParams(options, () => { this.close().catch(() => {}); });
      const content = new ComponentContent(ui, wrapBuilder(browser), params);
      const dismiss = (): Promise<void> => prompt.closeCustomDialog(content);
      try {
        await prompt.openCustomDialog(content, {
          alignment: DialogAlignment.Center,
          onWillDisappear: () => { if (this.dismiss === dismiss) this.dismiss = undefined; },
          onDidDisappear: () => content.dispose()
        });
        this.dismiss = dismiss;
      } catch (error) {
        content.dispose();
        throw error as Error;
      }
    });
  }

  close(): Promise<void> {
    return this.schedule(async () => { if (this.dismiss) await this.dismiss(); });
  }
}
