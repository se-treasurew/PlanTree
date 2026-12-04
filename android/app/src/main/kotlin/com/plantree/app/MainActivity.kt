package com.plantree.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var permissionRequest: MethodChannel.Result? = null
    private var backupDocuments: AndroidBackupDocuments? = null
    private var updateInstaller: AndroidUpdateInstaller? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        backupDocuments = AndroidBackupDocuments(this, flutterEngine.dartExecutor.binaryMessenger)
        updateInstaller = AndroidUpdateInstaller(this, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.plantree.app/reminders")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "replace" -> {
                            val workspace = requireNotNull(call.argument<String>("workspace_id"))
                            val plan = requireNotNull(call.argument<List<Map<String, Any?>>>("reminders"))
                            ReminderSchedule.replace(this, workspace, plan)
                            result.success(null)
                        }
                        "clear" -> {
                            ReminderSchedule.clear(this, requireNotNull(call.argument<String>("workspace_id")))
                            result.success(null)
                        }
                        "permission" -> result.success(ReminderSchedule.permission(this))
                        "requestPermission" -> requestReminderPermission(result)
                        "setPreferences" -> {
                            val notificationsEnabled = call.argument<Boolean>("notifications_enabled")
                            val exactAlarmsEnabled = call.argument<Boolean>("exact_alarms_enabled")
                            result.success(
                                ReminderSchedule.setPreferences(
                                    this,
                                    notificationsEnabled,
                                    exactAlarmsEnabled,
                                )
                            )
                        }
                        "notificationSettings" -> {
                            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
                            result.success(null)
                        }
                        "exactAlarmSettings" -> {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                                startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.fromParts("package", packageName, null)))
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (_: Exception) {
                    result.error("android_reminder_unavailable", "无法设置 Android 系统提醒。", null)
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (backupDocuments?.onActivityResult(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        backupDocuments?.close()
        backupDocuments = null
        updateInstaller?.close()
        updateInstaller = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun requestReminderPermission(result: MethodChannel.Result) {
        if (permissionRequest != null) {
            result.error("permission_busy", "系统提醒权限正在处理中。", null)
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            val prompt = getPreferences(MODE_PRIVATE)
            if (!prompt.getBoolean(PROMPTED, false) ||
                shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)) {
                prompt.edit().putBoolean(PROMPTED, true).apply()
                permissionRequest = result
                try {
                    requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATION_REQUEST)
                } catch (error: Exception) {
                    permissionRequest = null
                    throw error
                }
                return
            }
        }
        if (!ReminderSchedule.notificationsAllowed(this)) {
            startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName))
        }
        result.success(ReminderSchedule.permission(this))
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != NOTIFICATION_REQUEST) return
        val pending = permissionRequest
        permissionRequest = null
        try {
            ReminderSchedule.resume(this)
            pending?.success(ReminderSchedule.permission(this))
        } catch (_: Exception) {
            pending?.error("android_reminder_unavailable", "无法读取 Android 系统提醒权限。", null)
        }
    }

    private companion object {
        const val NOTIFICATION_REQUEST = 18374
        const val PROMPTED = "reminder_permission_prompted"
    }
}
