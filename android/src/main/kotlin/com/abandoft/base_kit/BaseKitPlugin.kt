package com.abandoft.base_kit

import android.app.Activity
import android.app.Dialog
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.Browser
import android.view.ViewGroup
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.Button
import android.widget.LinearLayout
import androidx.browser.customtabs.CustomTabsClient
import androidx.browser.customtabs.CustomTabsIntent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.*

class BaseKitPlugin : FlutterPlugin, ActivityAware, MethodChannel.MethodCallHandler {
    private lateinit var context: Context
    private lateinit var channel: MethodChannel
    private lateinit var scope: CoroutineScope
    private var activity: Activity? = null
    private var browser: Dialog? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        scope = MainScope()
        channel = MethodChannel(binding.binaryMessenger, "com.abandoft.base_kit")
        channel.setMethodCallHandler(this)
    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        onDetachedFromActivity()
        scope.cancel()
    }
    override fun onAttachedToActivity(binding: ActivityPluginBinding) { activity = binding.activity }
    override fun onDetachedFromActivity() { browser?.dismiss(); activity = null }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        scope.launch {
            try {
                val mode = call.argument<String>("mode")
                val value: Any? = when (call.method) {
                    "preferences.read", "preferences.write", "preferences.clear" -> PreferenceStore.handle(context, call)
                    "paths" -> paths(call.argument<String>("kind"), call.argument<String>("type"))
                    "supportsMode" -> when (mode) {
                        "inAppBrowserView" -> CustomTabsClient.getPackageName(context, null) != null
                        "externalNonBrowserApplication" -> Build.VERSION.SDK_INT >= 30
                        else -> true
                    }
                    "supportsClose" -> mode == "inAppWebView"
                    "closeWebView" -> { browser?.dismiss(); null }
                    "canLaunch" -> canLaunch(Uri.parse(call.argument<String>("url")))
                    "launch" -> {
                        val host = activity
                        if (host == null) {
                            result.error("NO_ACTIVITY", "Launching a URL requires a foreground activity.", null)
                            return@launch
                        }
                        launchUrl(host, call)
                    }
                    else -> { result.notImplemented(); return@launch }
                }
                result.success(value)
            } catch (e: ActivityNotFoundException) {
                result.error("ACTIVITY_NOT_FOUND", "No Activity found to handle intent { ${call.argument<String>("url")} }", null)
            } catch (e: UnsupportedOperationException) {
                result.error("unsupported", e.message, null)
            } catch (e: Exception) {
                result.error("base_kit", e.message, null)
            }
        }
    }

    private fun paths(kind: String?, type: String?): List<String>? {
        val external = mapOf("music" to Environment.DIRECTORY_MUSIC, "podcasts" to Environment.DIRECTORY_PODCASTS,
            "ringtones" to Environment.DIRECTORY_RINGTONES, "alarms" to Environment.DIRECTORY_ALARMS,
            "notifications" to Environment.DIRECTORY_NOTIFICATIONS, "pictures" to Environment.DIRECTORY_PICTURES,
            "movies" to Environment.DIRECTORY_MOVIES, "downloads" to Environment.DIRECTORY_DOWNLOADS,
            "dcim" to Environment.DIRECTORY_DCIM, "documents" to Environment.DIRECTORY_DOCUMENTS)
        return when (kind) {
            "cache", "temporary" -> listOfNotNull(context.cacheDir?.path)
            "support" -> listOfNotNull(context.filesDir?.path)
            "documents" -> listOfNotNull(context.getDir("flutter", Context.MODE_PRIVATE)?.path)
            "externalCache" -> context.externalCacheDirs?.mapNotNull { it?.path }
            "externalRoot" -> listOfNotNull(context.getExternalFilesDir(null)?.path)
            "external" -> context.getExternalFilesDirs(external[type])?.mapNotNull { it?.path }
            "downloads" -> context.getExternalFilesDirs(Environment.DIRECTORY_DOWNLOADS)?.mapNotNull { it?.path }?.take(1)
            else -> throw UnsupportedOperationException("No Android directory for $kind")
        }
    }

    private fun canLaunch(uri: Uri): Boolean {
        fun hasHandler(target: Uri): Boolean {
            val handler = Intent(Intent.ACTION_VIEW, target).resolveActivity(context.packageManager)
            return handler != null && !(handler.packageName == "com.android.fallback" &&
                handler.className == "com.android.fallback.Fallback")
        }
        if (hasHandler(uri)) return true
        // App Link visibility may hide the handler for one host while a browser is available.
        return uri.scheme in setOf("http", "https") && hasHandler(Uri.parse("${uri.scheme}://example.invalid/"))
    }

    private fun launchUrl(host: Activity, call: MethodCall): Boolean {
        val url = requireNotNull(call.argument<String>("url"))
        val uri = Uri.parse(url)
        val mode = call.argument<String>("mode")
        val headers = call.argument<Map<String, String>>("headers").orEmpty()
        val headerBundle = Bundle().apply { headers.forEach { (name, value) -> putString(name, value) } }
        val http = uri.scheme.equals("http", true) || uri.scheme.equals("https", true)
        if (http && mode in setOf("platformDefault", "inAppBrowserView", "inAppWebView")) {
            val preferCustomTabs = when (mode) {
                "inAppBrowserView" -> true
                "platformDefault" -> call.argument<Boolean>("javaScript") != false &&
                    call.argument<Boolean>("domStorage") != false
                else -> false
            }
            val customTabs = preferCustomTabs && headers.keys.all {
                it.lowercase(java.util.Locale.ROOT) in setOf("accept", "accept-language", "content-language", "content-type")
            } && CustomTabsClient.getPackageName(host, null) != null
            if (customTabs) {
                val tab = CustomTabsIntent.Builder().setShowTitle(call.argument<Boolean>("showTitle") == true).build()
                tab.intent.putExtra(Browser.EXTRA_HEADERS, headerBundle)
                try { tab.launchUrl(host, uri); return true } catch (_: ActivityNotFoundException) { }
            }
            showWebView(host, url, call, headers)
        } else {
            val intent = Intent(Intent.ACTION_VIEW, uri)
            intent.putExtra(Browser.EXTRA_HEADERS, headerBundle)
            if (mode == "externalNonBrowserApplication" && Build.VERSION.SDK_INT >= 30)
                intent.addFlags(Intent.FLAG_ACTIVITY_REQUIRE_NON_BROWSER)
            host.startActivity(intent)
        }
        return true
    }

    private fun showWebView(host: Activity, url: String, call: MethodCall, headers: Map<String, String>) {
        browser?.dismiss()
        val web = WebView(host)
        val dialog = object : Dialog(host, android.R.style.Theme_DeviceDefault_NoActionBar) {
            @Deprecated("Used on Android 12 and earlier")
            override fun onBackPressed() = back()

            fun back() { if (web.canGoBack()) web.goBack() else dismiss() }
        }
        if (Build.VERSION.SDK_INT >= 33) {
            dialog.onBackInvokedDispatcher.registerOnBackInvokedCallback(
                android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT, dialog::back)
        }
        web.settings.javaScriptEnabled = call.argument<Boolean>("javaScript") == true
        web.settings.domStorageEnabled = call.argument<Boolean>("domStorage") == true
        web.settings.allowFileAccess = false
        web.settings.allowContentAccess = false
        // Targeted links navigate in this view so Back returns to the originating page.
        web.settings.setSupportMultipleWindows(false)
        web.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean =
                request.url.scheme !in setOf("https", "http")
        }
        val layout = LinearLayout(host).apply { orientation = LinearLayout.VERTICAL }
        layout.addView(Button(host).apply { setText(android.R.string.cancel); setOnClickListener { dialog.dismiss() } })
        layout.addView(web, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1f))
        dialog.setContentView(layout)
        dialog.setOnDismissListener {
            if (browser === dialog) browser = null
            layout.removeView(web)
            web.destroy()
        }
        browser = dialog
        dialog.show()
        web.loadUrl(url, headers)
    }
}
