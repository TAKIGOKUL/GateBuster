package com.webie.gatestudy

import android.app.ActivityManager
import android.app.DownloadManager
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hosts the Flutter app and a small MethodChannel ("gate_study/platform") for:
 *  - focus lock: startLockTask / stopLockTask (screen pinning; the system's own
 *    escape gesture stays available) and isInLockTask,
 *  - study calls: showing over the lock screen while the incoming-call screen
 *    is up, and asking the system to dismiss the keyguard on Accept,
 *  - the Kokoro voice download: handed to Android's DownloadManager, which keeps
 *    going when the app is minimised or closed, shows its own progress
 *    notification, and resumes by itself after a dropped connection.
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

    private fun appBuild(): Int {
        val info = packageManager.getPackageInfo(packageName, 0)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode.toInt()
        } else {
            @Suppress("DEPRECATION")
            info.versionCode
        }
    }

    /** Opens the system installer, or the "allow installs" page when that comes first. */
    private fun installApk(path: String): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
            return false
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(path))
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION),
        )
        return true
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
                "downloadStart" -> {
                    try {
                        val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        val name = call.argument<String>("file") ?: "download.bin"
                        // An old copy would make DownloadManager pick another name.
                        getExternalFilesDir(null)?.let { java.io.File(it, name).delete() }
                        val req = DownloadManager.Request(Uri.parse(call.argument<String>("url")))
                            .setTitle(call.argument<String>("title") ?: "Download")
                            .setDescription(call.argument<String>("description") ?: "")
                            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE)
                            .setAllowedOverMetered(true)
                            .setAllowedOverRoaming(true)
                            .setDestinationInExternalFilesDir(this, null, name)
                        result.success(dm.enqueue(req))
                    } catch (e: Exception) {
                        result.success(null)
                    }
                }
                "downloadStatus" -> {
                    val id = (call.argument<Number>("id") ?: -1).toLong()
                    val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                    try {
                        dm.query(DownloadManager.Query().setFilterById(id)).use { c ->
                            if (c == null || !c.moveToFirst()) {
                                result.success(mapOf("status" to "missing"))
                                return@use
                            }
                            val status = when (c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))) {
                                DownloadManager.STATUS_SUCCESSFUL -> "done"
                                DownloadManager.STATUS_FAILED -> "failed"
                                DownloadManager.STATUS_PAUSED -> "paused"
                                DownloadManager.STATUS_PENDING -> "pending"
                                else -> "running"
                            }
                            val local = c.getString(c.getColumnIndexOrThrow(DownloadManager.COLUMN_LOCAL_URI))
                            result.success(mapOf(
                                "status" to status,
                                "got" to c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR)),
                                "total" to c.getLong(c.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES)),
                                "reason" to c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_REASON)),
                                "path" to (local?.let { Uri.parse(it).path })
                            ))
                        }
                    } catch (e: Exception) {
                        result.success(mapOf("status" to "missing"))
                    }
                }
                "downloadCancel" -> {
                    try {
                        val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                        dm.remove((call.argument<Number>("id") ?: -1).toLong())
                    } catch (_: Exception) {}
                    result.success(null)
                }
                "appBuild" -> result.success(appBuild())
                "installApk" -> {
                    try {
                        result.success(installApk(call.argument<String>("path")!!))
                    } catch (e: Exception) {
                        result.error("install", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
