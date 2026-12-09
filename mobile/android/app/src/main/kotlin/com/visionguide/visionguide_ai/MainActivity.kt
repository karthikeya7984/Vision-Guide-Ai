package com.visionguide.visionguide_ai

import android.app.ActivityManager
import android.content.Context
import android.hardware.camera2.CameraManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Exposes device capabilities to the adaptive AI runtime. These values are
 * hints only: the runtime still falls back to the CPU when acceleration fails.
 */
class MainActivity : FlutterActivity() {

    private val channelName = "com.visionguide/device"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                if (call.method != "capabilities") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                try {
                    val memoryInfo = ActivityManager.MemoryInfo()
                    val activityManager =
                        getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
                    activityManager.getMemoryInfo(memoryInfo)

                    val cameraManager =
                        getSystemService(Context.CAMERA_SERVICE) as CameraManager
                    val cameraCount = try {
                        cameraManager.cameraIdList.size
                    } catch (error: Exception) {
                        1
                    }

                    val payload = mapOf(
                        "arSupported" to
                            packageManager.hasSystemFeature("android.hardware.camera.ar"),
                        // OpenGL ES 3 is required by every phone that runs Flutter.
                        "gpuSupported" to true,
                        "nnapiSupported" to (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1),
                        "totalMemoryMb" to (memoryInfo.totalMem / (1024 * 1024)).toInt(),
                        "cameraCount" to cameraCount,
                        "sdkInt" to Build.VERSION.SDK_INT
                    )
                    result.success(payload)
                } catch (error: Exception) {
                    result.error("CAPABILITY_ERROR", error.message, null)
                }
            }
    }
}
