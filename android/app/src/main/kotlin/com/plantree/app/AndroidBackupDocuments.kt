package com.plantree.app

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.concurrent.Executors

internal class AndroidBackupDocuments(
    private val activity: Activity,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "com.plantree.app/backup")
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var picker: MethodChannel.Result? = null
    private var writer: MethodChannel.Result? = null
    private var selectedUri: Uri? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "pick" -> chooseDocument(call.argument<String>("name"), result)
                "write" -> writeDocument(
                    call.argument<String>("uri"), call.argument<String>("content"), result,
                )
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun chooseDocument(name: String?, result: MethodChannel.Result) {
        if (picker != null || writer != null) {
            result.error("backup_busy", "正在导出备份。", null)
            return
        }
        if (name.isNullOrBlank()) {
            result.error("backup_invalid_name", "备份文件名不能为空。", null)
            return
        }
        selectedUri = null
        picker = result
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/json"
            putExtra(Intent.EXTRA_TITLE, name)
        }
        try {
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (_: RuntimeException) {
            picker = null
            result.error("backup_picker_unavailable", "无法打开系统文件保存窗口。", null)
        }
    }

    @Suppress("DEPRECATION")
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val pending = picker ?: return true
        picker = null
        if (resultCode != Activity.RESULT_OK) {
            pending.success(null)
            return true
        }
        val uri = data?.data
        if (uri == null || uri.scheme != ContentResolver.SCHEME_CONTENT) {
            pending.error("backup_invalid_uri", "系统未返回可写入的备份文件。", null)
            return true
        }
        selectedUri = uri
        pending.success(uri.toString())
        return true
    }

    private fun writeDocument(uriName: String?, content: String?, result: MethodChannel.Result) {
        val uri = selectedUri
        if (uri == null || uri.toString() != uriName || content == null || writer != null) {
            result.error("backup_invalid_uri", "请先选择此次导出的备份文件。", null)
            return
        }
        selectedUri = null
        writer = result
        val resolver = activity.contentResolver
        worker.execute {
            val saved = try {
                val stream = resolver.openOutputStream(uri, "wt") ?: throw IOException()
                stream.bufferedWriter(Charsets.UTF_8).use { it.write(content) }
                true
            } catch (_: IOException) {
                false
            } catch (_: RuntimeException) {
                false
            }
            main.post {
                if (writer === result) {
                    writer = null
                    if (saved) {
                        result.success(null)
                    } else {
                        result.error("backup_write_failed", "无法写入选择的备份文件。", null)
                    }
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        picker?.success(null)
        picker = null
        writer?.error("backup_closed", "备份窗口已关闭。", null)
        writer = null
        selectedUri = null
        worker.shutdown()
    }

    private companion object {
        const val REQUEST_CODE = 18375
    }
}
