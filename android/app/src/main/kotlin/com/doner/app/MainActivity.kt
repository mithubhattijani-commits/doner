package com.doner.app

import android.app.DownloadManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.googlemobileads.GoogleMobileAdsPlugin
import java.io.File

class MainActivity : FlutterActivity() {
    private val updaterChannel = "doner/updater"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        GoogleMobileAdsPlugin.registerNativeAdFactory(
            flutterEngine, "donerNative", DonerNativeAdFactory(applicationContext))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> {
                        val canInstall = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(canInstall)
                    }
                    "openInstallSettings" -> {
                        val intent = Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:$packageName"),
                        )
                        startActivity(intent)
                        result.success(null)
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("NO_PATH", "Missing APK path", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val apkFile = File(path)
                            // NOTE: Doner's FileProvider authority is
                            // "<package>.fileProvider" (camelCase) in
                            // AndroidManifest.xml — keep them in sync.
                            val uri: Uri = FileProvider.getUriForFile(
                                this,
                                "$packageName.fileProvider",
                                apkFile,
                            )
                            val intent = Intent(Intent.ACTION_INSTALL_PACKAGE).apply {
                                data = uri
                                flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("INSTALL_FAILED", e.message, null)
                        }
                    }
                    "downloadApk" -> {
                        val url = call.argument<String>("url")
                        val fileName = call.argument<String>("fileName") ?: "doner-update.apk"
                        if (url == null) {
                            result.error("NO_URL", "Missing download URL", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                            val request = DownloadManager.Request(Uri.parse(url)).apply {
                                setTitle("Doner Update")
                                setDescription("Downloading update...")
                                setNotificationVisibility(
                                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED
                                )
                                setDestinationInExternalFilesDir(
                                    this@MainActivity,
                                    Environment.DIRECTORY_DOWNLOADS,
                                    fileName,
                                )
                                setAllowedOverMetered(true)
                                setAllowedOverRoaming(false)
                            }
                            val downloadId = dm.enqueue(request)
                            result.success(downloadId)
                        } catch (e: Exception) {
                            result.error("DOWNLOAD_FAILED", e.message, null)
                        }
                    }
                    "downloadStatus" -> {
                        val downloadId = call.argument<Long>("downloadId")
                            ?: call.argument<Int>("downloadId")?.toLong()
                        if (downloadId == null) {
                            result.error("NO_ID", "Missing download ID", null)
                            return@setMethodCallHandler
                        }
                        try {
                            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                            val query = DownloadManager.Query().setFilterById(downloadId)
                            val cursor = dm.query(query)
                            if (cursor.moveToFirst()) {
                                val statusIdx = cursor.getColumnIndex(DownloadManager.COLUMN_STATUS)
                                val downloadedIdx = cursor.getColumnIndex(
                                    DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR
                                )
                                val totalIdx = cursor.getColumnIndex(
                                    DownloadManager.COLUMN_TOTAL_SIZE_BYTES
                                )
                                val uriIdx = cursor.getColumnIndex(
                                    DownloadManager.COLUMN_LOCAL_URI
                                )
                                val status = when (cursor.getInt(statusIdx)) {
                                    DownloadManager.STATUS_SUCCESSFUL -> "success"
                                    DownloadManager.STATUS_FAILED -> "failed"
                                    DownloadManager.STATUS_RUNNING -> "running"
                                    DownloadManager.STATUS_PENDING -> "pending"
                                    DownloadManager.STATUS_PAUSED -> "paused"
                                    else -> "unknown"
                                }
                                val map = mapOf(
                                    "status" to status,
                                    "bytesDownloaded" to cursor.getLong(downloadedIdx),
                                    "bytesTotal" to cursor.getLong(totalIdx),
                                    "localUri" to (cursor.getString(uriIdx) ?: ""),
                                )
                                cursor.close()
                                result.success(map)
                            } else {
                                cursor.close()
                                result.success(mapOf("status" to "not_found"))
                            }
                        } catch (e: Exception) {
                            result.error("QUERY_FAILED", e.message, null)
                        }
                    }
                    "removeDownload" -> {
                        // v1.0.9 (Jaani Build 13 mirror): removes a
                        // DownloadManager entry AND its (partial)
                        // file — the cleanup half of the Dart side's
                        // enqueue-time reconciliation. Without it a
                        // failed entry + its file stayed forever and
                        // poisoned retries.
                        try {
                            val downloadId =
                                (call.argument<Any>("downloadId") as? Number)?.toLong()
                            if (downloadId == null) {
                                result.error("NO_ID", "Missing download ID", null)
                                return@setMethodCallHandler
                            }
                            val dm = getSystemService(Context.DOWNLOAD_SERVICE) as DownloadManager
                            val removed = dm.remove(downloadId)
                            result.success(removed > 0)
                        } catch (e: Exception) {
                            result.error("REMOVE_FAILED", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        super.cleanUpFlutterEngine(flutterEngine)
        GoogleMobileAdsPlugin.unregisterNativeAdFactory(flutterEngine, "donerNative")
    }
}
