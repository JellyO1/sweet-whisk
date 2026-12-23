package com.sweetwhisk.sweet_whisk

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val updaterChannel = "com.sweetwhisk.sweet_whisk/updater"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, updaterChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstallPackages" -> result.success(canInstallPackages())
                    "openInstallPermissionSettings" -> {
                        if (openInstallPermissionSettings()) {
                            result.success(null)
                        } else {
                            result.error(
                                "install_failed",
                                "Could not open the install permission settings.",
                                null,
                            )
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("invalid_file", "Missing APK path.", null)
                        } else {
                            installApk(path, result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canInstallPackages(): Boolean =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            packageManager.canRequestPackageInstalls()
        } else {
            true
        }

    private fun openInstallPermissionSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            val intent = Intent(
                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                Uri.parse("package:$packageName"),
            ).apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK) }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun installApk(rawPath: String, result: MethodChannel.Result) {
        if (!canInstallPackages()) {
            result.error(
                "permission_required",
                "Sweet Whisk is not allowed to install unknown apps yet.",
                null,
            )
            return
        }
        try {
            val updatesDir = File(cacheDir, "updates").canonicalFile
            val apk = File(rawPath).canonicalFile
            val insideUpdatesDir = apk.path.startsWith(updatesDir.path + File.separator)
            if (!insideUpdatesDir || !apk.name.endsWith(".apk") || !apk.isFile) {
                result.error(
                    "invalid_file",
                    "The update file is not a verified download.",
                    null,
                )
                return
            }
            val uri = FileProvider.getUriForFile(
                this,
                "$packageName.updater.fileprovider",
                apk,
            )
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            startActivity(intent)
            result.success(null)
        } catch (e: ActivityNotFoundException) {
            result.error("install_failed", e.message ?: "No installer available.", null)
        } catch (e: Exception) {
            result.error("install_failed", e.message ?: "Could not open installer.", null)
        }
    }
}
