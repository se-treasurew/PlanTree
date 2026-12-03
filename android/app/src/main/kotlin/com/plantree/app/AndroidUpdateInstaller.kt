package com.plantree.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

class AndroidUpdateInstaller(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "com.plantree.app/app_update")

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "installApk" -> {
                        installApk(requireNotNull(call.argument<String>("path")))
                        result.success(null)
                    }
                    "openExternalUrl" -> {
                        openExternalUrl(requireNotNull(call.argument<String>("url")))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: ActivityNotFoundException) {
                result.error("android_update_no_handler", "未找到可处理此操作的系统应用。", null)
            } catch (error: Exception) {
                result.error("android_update_unavailable", error.message ?: "无法启动系统安装器。", null)
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }

    private fun installApk(rawPath: String) {
        val updateRoot = File(activity.cacheDir, "updates").canonicalFile
        val artifact = File(rawPath).canonicalFile
        require(artifact.isFile && artifact.extension.equals("apk", ignoreCase = true)) {
            "找不到已校验的 APK 更新文件。"
        }
        require(artifact.toRelativeString(updateRoot).isNotEmpty() &&
            !artifact.toRelativeString(updateRoot).startsWith("..")) {
            "更新文件不在应用更新缓存目录中。"
        }
        val contentUri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.fileprovider",
            artifact,
        )
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(contentUri, APK_MIME)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(intent)
    }

    private fun openExternalUrl(rawUrl: String) {
        val uri = Uri.parse(rawUrl)
        require(uri.scheme.equals("https", ignoreCase = true) &&
            uri.host.equals("github.com", ignoreCase = true)) {
            "仅允许打开 GitHub 发布页。"
        }
        activity.startActivity(Intent(Intent.ACTION_VIEW, uri))
    }

    private companion object {
        const val APK_MIME = "application/vnd.android.package-archive"
    }
}
