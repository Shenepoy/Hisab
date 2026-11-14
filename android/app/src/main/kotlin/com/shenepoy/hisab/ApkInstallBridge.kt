package com.shenepoy.hisab

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Verified sideload installer used by FOSS and test builds.
 *
 * Production Play builds keep the Dart channel but must not declare
 * REQUEST_INSTALL_PACKAGES or the FileProvider.
 */
object ApkInstallBridge {
    private const val CHANNEL = "hisab/apk_install"
    private const val MIME_APK = "application/vnd.android.package-archive"

    fun register(engine: FlutterEngine, activity: Activity) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "supportedAbis" -> result.success(Build.SUPPORTED_ABIS.toList())
                    "canRequestPackageInstalls" -> result.success(canInstall(activity))
                    "openInstallPermissionSettings" -> {
                        openInstallSettings(activity)
                        result.success(null)
                    }
                    "verifyApk" -> {
                        val path = call.argument<String>("path")
                        val expectedPackage = call.argument<String>("expectedPackage")
                        if (path.isNullOrBlank() || expectedPackage.isNullOrBlank()) {
                            result.error("invalid_args", "Missing path or package", null)
                            return@setMethodCallHandler
                        }
                        try {
                            result.success(verify(activity, path, expectedPackage))
                        } catch (e: Exception) {
                            result.error("verify_failed", e.message, null)
                        }
                    }
                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("invalid_args", "Missing path", null)
                            return@setMethodCallHandler
                        }
                        try {
                            install(activity, path)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("install_failed", e.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canInstall(activity: Activity): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            activity.packageManager.canRequestPackageInstalls()
        } else {
            true
        }
    }

    private fun openInstallSettings(activity: Activity) {
        val uri = Uri.parse("package:${activity.packageName}")
        val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, uri)
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        activity.startActivity(intent)
    }

    private fun verify(
        activity: Activity,
        path: String,
        expectedPackage: String,
    ): Map<String, Any?> {
        val file = File(path)
        if (!file.isFile) {
            throw IllegalStateException("apk_missing")
        }
        val archiveFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }
        val archive = activity.packageManager.getPackageArchiveInfo(path, archiveFlags)
            ?: throw IllegalStateException("apk_unreadable")
        if (archive.packageName != expectedPackage) {
            throw IllegalStateException("package_mismatch")
        }
        val remoteCode = packageVersionCode(archive)
        val installed = installedPackage(activity, expectedPackage)
            ?: throw IllegalStateException("package_not_installed")
        if (remoteCode <= packageVersionCode(installed)) {
            throw IllegalStateException("version_not_newer")
        }
        if (!sameSigner(archive, installed)) {
            throw IllegalStateException("signer_mismatch")
        }
        return mapOf(
            "packageName" to archive.packageName,
            "versionCode" to remoteCode,
            "versionName" to archive.versionName,
        )
    }

    private fun install(activity: Activity, path: String) {
        val file = File(path)
        if (!file.isFile) {
            throw IllegalStateException("apk_missing")
        }
        val uri = FileProvider.getUriForFile(
            activity,
            "${activity.packageName}.apkupdate",
            file,
        )
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, MIME_APK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        activity.startActivity(intent)
    }

    private fun installedPackage(activity: Activity, packageName: String): PackageInfo? {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                activity.packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(
                        PackageManager.GET_SIGNING_CERTIFICATES.toLong(),
                    ),
                )
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                @Suppress("DEPRECATION")
                activity.packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES,
                )
            } else {
                @Suppress("DEPRECATION")
                activity.packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNATURES,
                )
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
    }

    private fun packageVersionCode(info: PackageInfo): Long {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            info.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            info.versionCode.toLong()
        }
    }

    private fun sameSigner(archive: PackageInfo, installed: PackageInfo): Boolean {
        val archiveSigners = signerBytes(archive)
        val installedSigners = signerBytes(installed)
        if (archiveSigners.isEmpty() || installedSigners.isEmpty()) return false
        return archiveSigners.any { remote ->
            installedSigners.any { local -> remote.contentEquals(local) }
        }
    }

    private fun signerBytes(info: PackageInfo): List<ByteArray> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            val signing = info.signingInfo ?: return emptyList()
            val current = signing.apkContentsSigners?.map { it.toByteArray() }.orEmpty()
            if (current.isNotEmpty()) return current
            return signing.signingCertificateHistory?.map { it.toByteArray() }.orEmpty()
        }
        @Suppress("DEPRECATION")
        return info.signatures?.map { it.toByteArray() }.orEmpty()
    }
}
