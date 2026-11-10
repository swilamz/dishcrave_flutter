package com.dishcrave.dishcrave_flutter

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "dishcrave/permissions"
    private val requestCode = 4401
    private var pending: MethodChannel.Result? = null
    private var pendingKind: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                val kind = call.argument<String>("kind")
                when (call.method) {
                    "status" -> result.success(status(kind))
                    "request" -> request(kind, result)
                    "openSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.fromParts("package", packageName, null)),
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun permissionFor(kind: String?): String? = when (kind) {
        "camera" -> Manifest.permission.CAMERA
        "notifications" ->
            if (Build.VERSION.SDK_INT >= 33) Manifest.permission.POST_NOTIFICATIONS else null
        else -> null
    }

    private fun status(kind: String?): String {
        if (kind == "photos") return "picker"
        val permission = permissionFor(kind) ?: return "granted"
        if (ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED) {
            return "granted"
        }
        val asked = getSharedPreferences("dishcrave_permissions", MODE_PRIVATE)
            .getBoolean(permission, false)
        val rationale = ActivityCompat.shouldShowRequestPermissionRationale(this, permission)
        return if (asked && !rationale) "permanent" else "unknown"
    }

    private fun request(kind: String?, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Another permission request is already open.", null)
            return
        }
        if (kind == "photos") {
            result.success("picker")
            return
        }
        val permission = permissionFor(kind)
        if (permission == null) {
            result.success("granted")
            return
        }
        if (ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED) {
            result.success("granted")
            return
        }
        pending = result
        pendingKind = kind
        getSharedPreferences("dishcrave_permissions", MODE_PRIVATE)
            .edit()
            .putBoolean(permission, true)
            .apply()
        ActivityCompat.requestPermissions(this, arrayOf(permission), requestCode)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != this.requestCode) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pending?.success(if (granted) "granted" else status(pendingKind).let {
            if (it == "permanent") "permanent" else "denied"
        })
        pending = null
        pendingKind = null
    }
}
