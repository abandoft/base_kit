#if os(iOS)
import UIKit
import WebKit

enum PageLoad { case loaded, failed, dismissed }

final class BaseKitWebView: UIViewController, WKUIDelegate, WKNavigationDelegate {
    private let url: URL
    private let options: [String: Any]
    var onInitialLoad: ((PageLoad) -> Void)?
    init(url: URL, options: [String: Any]) {
        self.url = url
        self.options = options
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { return nil }
    override func loadView() {
        let config = WKWebViewConfiguration()
        let javaScript = options["javaScript"] as? Bool ?? true
        if #available(iOS 14.0, *) {
            config.defaultWebpagePreferences.allowsContentJavaScript = javaScript
        } else {
            config.preferences.javaScriptEnabled = javaScript
        }
        if options["domStorage"] as? Bool == false {
            config.websiteDataStore = .nonPersistent()
            let script = "for (const k of ['localStorage','sessionStorage']) Object.defineProperty(window,k,{get:()=>undefined});"
            config.userContentController.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: false))
        }
        let web = WKWebView(frame: .zero, configuration: config)
        web.uiDelegate = self
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        view = web
        navigationItem.title = url.host
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        var request = URLRequest(url: url)
        request.allHTTPHeaderFields = options["headers"] as? [String: String]
        web.load(request)
    }
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, let scheme = action.request.url?.scheme?.lowercased(),
           ["http", "https"].contains(scheme) { webView.load(action.request) }
        return nil
    }
    private func finish(_ outcome: PageLoad) {
        onInitialLoad?(outcome)
        onInitialLoad = nil
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(.loaded) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish(.failed) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish(.failed) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(.failed) }
    @objc private func close() {
        finish(.dismissed)
        dismiss(animated: true)
    }
}
#endif
