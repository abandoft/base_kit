import Foundation
#if os(iOS)
import Flutter
import SafariServices
import UIKit
#else
import FlutterMacOS
import AppKit
#endif

public final class BaseKitPlugin: NSObject, FlutterPlugin {
    #if os(iOS)
    private weak var flutterHost: UIViewController?
    private weak var browser: UIViewController?
    private var initialLoads: [ObjectIdentifier: (url: URL, reply: FlutterResult)] = [:]
    #endif

    public static func register(with registrar: FlutterPluginRegistrar) {
        let plugin = BaseKitPlugin()
        #if os(iOS)
        plugin.flutterHost = registrar.viewController
        let messenger = registrar.messenger()
        #else
        let messenger = registrar.messenger
        #endif
        registrar.addMethodCallDelegate(plugin, channel: FlutterMethodChannel(name: "com.abandoft.base_kit", binaryMessenger: messenger))
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let args = call.arguments as? [String: Any] ?? [:]
        let mode = args["mode"] as? String ?? "platformDefault"
        switch call.method {
        case "paths":
            if args["kind"] as? String == "group", let group = args["group"] as? String {
                let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
                result(url.map { [$0.path] } ?? [])
                return
            }
            do {
                guard let path = try directory(args["kind"] as? String) else {
                    result(FlutterError(code: "unsupported", message: "Directory unavailable on this platform", details: nil))
                    return
                }
                result([path.path])
            } catch { result(FlutterError(code: "directory", message: error.localizedDescription, details: nil)) }
        case "preferences.read", "preferences.write", "preferences.clear":
            do { result(try ApplePreferences.handle(call.method, args)) }
            catch { result(FlutterError(code: "preferences", message: error.localizedDescription, details: nil)) }
        case "supportsMode":
            #if os(iOS)
            result(true)
            #else
            result(["platformDefault", "externalApplication"].contains(mode))
            #endif
        case "supportsClose":
            #if os(iOS)
            result(["inAppBrowserView", "inAppWebView"].contains(mode))
            #else
            result(false)
            #endif
        case "closeWebView":
            #if os(iOS)
            if let browser = browser {
                finishLoad(browser, .dismissed)
                browser.dismiss(animated: true) { result(nil) }
                return
            }
            #endif
            result(nil)
        case "launch", "canLaunch":
            let text = args["url"] as? String ?? ""
            guard let url = URL(string: text) else {
                #if os(macOS)
                let details: String? = "Provided URL: \(text)"
                #else
                let details: String? = nil
                #endif
                result(FlutterError(code: "argument_error", message: "Unable to parse URL", details: details))
                return
            }
            guard url.scheme != nil else { result(false); return }
            #if os(iOS)
            if call.method == "canLaunch" { result(UIApplication.shared.canOpenURL(url)); return }
            let web = ["http", "https"].contains(url.scheme?.lowercased() ?? "")
            if web && ["platformDefault", "inAppBrowserView", "inAppWebView"].contains(mode) {
                let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                let root = flutterHost ?? scenes.filter({ $0.activationState == .foregroundActive })
                    .flatMap({ $0.windows }).first(where: { $0.isKeyWindow })?.rootViewController
                guard var presenter = root, presenter.viewIfLoaded?.window != nil else {
                    result(FlutterError(code: "no_ui_available", message: "No view controller available", details: nil))
                    return
                }
                while let current = presenter.presentedViewController { presenter = current }
                let customSettings = !(args["headers"] as? [String: String] ?? [:]).isEmpty ||
                    args["javaScript"] as? Bool == false || args["domStorage"] as? Bool == false
                let useWebView = mode == "inAppWebView" && customSettings
                let view: UIViewController
                if useWebView {
                    let page = BaseKitWebView(url: url, options: args)
                    let navigation = UINavigationController(rootViewController: page)
                    page.onInitialLoad = { [weak self, weak navigation] outcome in
                        if let navigation = navigation { self?.finishLoad(navigation, outcome) }
                    }
                    view = navigation
                } else {
                    let safari = SFSafariViewController(url: url)
                    safari.delegate = self
                    view = safari
                }
                browser = view
                initialLoads[ObjectIdentifier(view)] = (url, result)
                presenter.present(view, animated: true)
                view.presentationController?.delegate = self
            } else {
                UIApplication.shared.open(url, options: [.universalLinksOnly: mode == "externalNonBrowserApplication"]) { result($0) }
            }
            #else
            if call.method == "canLaunch" { result(NSWorkspace.shared.urlForApplication(toOpen: url) != nil) }
            else { result(NSWorkspace.shared.open(url)) }
            #endif
        default: result(FlutterMethodNotImplemented)
        }
    }

    private func directory(_ kind: String?) throws -> URL? {
        let fm = FileManager.default
        let location: FileManager.SearchPathDirectory
        switch kind {
        case "temporary", "cache": location = .cachesDirectory
        case "support": location = .applicationSupportDirectory
        case "documents": location = .documentDirectory
        case "library": location = .libraryDirectory
        case "downloads": location = .downloadsDirectory
        default: return nil
        }
        var url = try fm.url(for: location, in: .userDomainMask, appropriateFor: nil, create: false)
        #if os(macOS)
        if (location == .cachesDirectory || location == .applicationSupportDirectory),
           let id = Bundle.main.bundleIdentifier {
            url.appendPathComponent(id, isDirectory: true)
        }
        #endif
        if location == .cachesDirectory || location == .applicationSupportDirectory {
            try fm.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }
}

#if os(iOS)
extension BaseKitPlugin: SFSafariViewControllerDelegate, UIAdaptivePresentationControllerDelegate {
    private func finishLoad(_ view: UIViewController, _ outcome: PageLoad) {
        guard let request = initialLoads.removeValue(forKey: ObjectIdentifier(view)) else { return }
        switch outcome {
        case .loaded: request.reply(true)
        case .dismissed: request.reply(false)
        case .failed: request.reply(FlutterError(code: "Error", message: "Error while launching \(request.url)", details: nil))
        }
    }

    public func safariViewController(_ controller: SFSafariViewController, didCompleteInitialLoad success: Bool) {
        finishLoad(controller, success ? .loaded : .failed)
    }

    public func safariViewControllerDidFinish(_ controller: SFSafariViewController) {
        finishLoad(controller, .dismissed)
    }

    public func presentationControllerDidDismiss(_ controller: UIPresentationController) {
        finishLoad(controller.presentedViewController, .dismissed)
    }
}
#endif
