package app.lumestead.client

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var oauthChannel: MethodChannel? = null
    private var pendingRedirectUri: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        oauthChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "app.lumestead.client/oauth"
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "clearPendingRedirect" -> {
                        pendingRedirectUri = null
                        result.success(null)
                    }
                    "consumePendingRedirect" -> {
                        val uri = pendingRedirectUri
                        pendingRedirectUri = null
                        result.success(uri)
                    }
                    else -> result.notImplemented()
                }
            }
        }
        pendingRedirectUri?.let { uri ->
            pendingRedirectUri = null
            oauthChannel?.invokeMethod("onOAuthRedirect", uri)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        captureOAuthUri(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureOAuthUri(intent)
    }

    private fun captureOAuthUri(intent: Intent?) {
        val data = intent?.data ?: return
        if (data.path == "/oauth2redirect") {
            val uriStr = data.toString()
            val ch = oauthChannel
            if (ch != null) {
                ch.invokeMethod("onOAuthRedirect", uriStr)
            } else {
                pendingRedirectUri = uriStr
            }
        }
    }
}
