package com.example.sift

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Receives "Share → Sift" from other apps (ACTION_SEND with text, which is
 * how Instagram, TikTok, YouTube and browsers share links) and hands the
 * text to Flutter on the `sift/share` channel.
 */
class MainActivity : FlutterActivity() {
    private val pending = mutableListOf<String>()
    private var channel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sift/share").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeShared" -> {
                        result.success(ArrayList(pending))
                        pending.clear()
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // a cold start from the share sheet: Flutter picks it up with takeShared
        if (savedInstanceState == null) collect(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (collect(intent)) {
            // app already running: push it straight to Flutter
            channel?.invokeMethod("shared", ArrayList(pending))
            pending.clear()
        }
    }

    /** Returns true when the intent carried something to save. */
    private fun collect(intent: Intent?): Boolean {
        if (intent == null) return false
        val texts = mutableListOf<String>()
        when (intent.action) {
            Intent.ACTION_SEND -> {
                intent.getStringExtra(Intent.EXTRA_TEXT)?.let { texts.add(it) }
                    ?: intent.getStringExtra(Intent.EXTRA_SUBJECT)?.let { texts.add(it) }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                intent.getStringArrayListExtra(Intent.EXTRA_TEXT)?.let { texts.addAll(it) }
            }
            Intent.ACTION_VIEW -> intent.dataString?.let { texts.add(it) }
        }
        val clean = texts.map { it.trim() }.filter { it.isNotEmpty() }
        // consume it so a rotation or re-launch doesn't save it twice
        intent.action = null
        if (clean.isEmpty()) return false
        pending.addAll(clean)
        return true
    }
}
