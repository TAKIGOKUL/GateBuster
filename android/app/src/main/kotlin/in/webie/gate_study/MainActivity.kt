package `in`.webie.gate_study

import android.app.ActivityManager
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Hosts the Flutter app and a small MethodChannel ("gate_study/platform") for:
 *  - focus lock: startLockTask / stopLockTask (screen pinning; the system's own
 *    escape gesture stays available) and isInLockTask,
 *  - study calls: showing over the lock screen while the incoming-call screen
 *    is up, and asking the system to dismiss the keyguard on Accept.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "gate_study/platform"

        // Intent actions used by flutter_local_notifications for a tapped
        // notification / full-screen intent and for actions that open the app.
        private const val SELECT_NOTIFICATION = "SELECT_NOTIFICATION"
        private const val SELECT_FOREGROUND_NOTIFICATION = "SELECT_FOREGROUND_NOTIFICATION"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Draw into the display cutout area too (immersive mode hides the bars).
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val attrs = window.attributes
            attrs.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            window.attributes = attrs
        }
        handleCallIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleCallIntent(intent)
    }

    /** A study call (full-screen intent or a tap on it) may arrive while the phone is locked. */
    private fun handleCallIntent(intent: Intent?) {
        val action = intent?.action ?: return
        if (action == SELECT_NOTIFICATION || action == SELECT_FOREGROUND_NOTIFICATION) {
            setShowOverLock(true)
        }
    }

    private fun setShowOverLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    private fun isInLockTask(): Boolean {
        val am = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        return am.lockTaskModeState != ActivityManager.LOCK_TASK_MODE_NONE
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "startLockTask" -> {
                    try {
                        // Not a device-owner app, so Android uses screen pinning and
                        // asks the user to confirm. Its unpin gesture always works.
                        if (!isInLockTask()) startLockTask()
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "stopLockTask" -> {
                    try {
                        if (isInLockTask()) stopLockTask()
                        result.success(true)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "isInLockTask" -> result.success(isInLockTask())
                "setShowOverLock" -> {
                    setShowOverLock(call.argument<Boolean>("on") == true)
                    result.success(null)
                }
                "dismissKeyguard" -> {
                    val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                    if (km.isKeyguardLocked) {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            km.requestDismissKeyguard(this, null)
                        } else {
                            @Suppress("DEPRECATION")
                            window.addFlags(WindowManager.LayoutParams.FLAG_DISMISS_KEYGUARD)
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
