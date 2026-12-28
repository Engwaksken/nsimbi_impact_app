package com.nsimbi.nsimbi_impact

import android.app.Activity
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Voice entry for the books: opens the phone's own speech screen (the same
 * Android recogniser the existing app uses) and hands the words back to
 * Flutter. The speech app records the audio, so this app needs no microphone
 * permission and no extra package.
 *
 * Calling a client: opens the phone's dialer with the number filled in. The
 * officer presses call themselves, so no phone permission is needed.
 */
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setFrameworkHandlesBack(true)
        createPaymentsChannel()
    }

    /** High importance, so payment reminders pop up on screen. Same id as PUSH_CHANNEL on the server. */
    private fun createPaymentsChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val channel = NotificationChannel("payments", "Loan payments", NotificationManager.IMPORTANCE_HIGH)
        channel.description = "Reminders before a loan payment is due"
        getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
    }

    /**
     * The app always handles the back button itself (AudienceRouter in
     * lib/app.dart). Otherwise Android closes the app on Back while Flutter is
     * still starting, or whenever a screen reports nothing to go back to.
     */
    override fun setFrameworkHandlesBack(frameworkHandlesBack: Boolean) {
        super.setFrameworkHandlesBack(true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "available" -> result.success(speechIntent("en").resolveActivity(packageManager) != null)
                "listen" -> listen(call.argument<String>("locale") ?: "en", call.argument<String>("prompt"), result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PHONE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "dial" -> result.success(dial(call.argument<String>("number") ?: ""))
                else -> result.notImplemented()
            }
        }
    }

    private fun dial(number: String): Boolean {
        val digits = number.filter { it.isDigit() || it == '+' }
        if (digits.length < 7) return false
        return try {
            startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:$digits")))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun speechIntent(locale: String): Intent =
        Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
        }

    private fun listen(locale: String, prompt: String?, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Already listening", null)
            return
        }
        val intent = speechIntent(locale)
        if (!prompt.isNullOrBlank()) intent.putExtra(RecognizerIntent.EXTRA_PROMPT, prompt)
        try {
            pending = result
            startActivityForResult(intent, REQUEST_SPEECH)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("unavailable", "No speech recogniser on this phone", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SPEECH) return
        val result = pending ?: return
        pending = null
        if (resultCode == Activity.RESULT_OK) {
            val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
            result.success(text)
        } else {
            // Cancelled, nothing heard, or the language is not available.
            result.success(null)
        }
    }

    companion object {
        private const val CHANNEL = "nsimbi/speech"
        private const val PHONE_CHANNEL = "nsimbi/phone"
        private const val REQUEST_SPEECH = 4471
    }
}
