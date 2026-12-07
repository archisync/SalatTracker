package com.salattracker.app

import android.Manifest
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.Surface
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

class UpdateFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    private val reqNotif = 5101
    private val reqRingtone = 5102
    private val reqAudioFile = 5103
    private val reqSave = 5104
    private val reqOpen = 5105

    private var pendingResult: MethodChannel.Result? = null
    private var pendingSaveContent: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "salat_tracker/android").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "schedule" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                        AlarmStore.savePayload(this, JSONObject(args))
                        AlarmScheduler.scheduleNext(this)
                        result.success(true)
                    }
                    "cancelAll" -> {
                        AlarmStore.clear(this)
                        AlarmScheduler.cancel(this)
                        AlarmScheduler.refreshWidgetsOnly(this)
                        result.success(true)
                    }
                    "testAlarm" -> {
                        val args = call.arguments as? Map<*, *> ?: emptyMap<String, Any>()
                        AlarmScheduler.deliver(this, AlarmEvent.fromJson(JSONObject(args)))
                        result.success(true)
                    }
                    "permissions" -> result.success(permissions())
                    "requestNotifications" -> requestNotifications(result)
                    "requestBattery" -> { requestBattery(); result.success(true) }
                    "openExactAlarm" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            open(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, pkgUri()))
                        }
                        result.success(true)
                    }
                    "openFullScreen" -> {
                        if (Build.VERSION.SDK_INT >= 34) {
                            open(Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, pkgUri()))
                        } else {
                            openNotificationSettings()
                        }
                        result.success(true)
                    }
                    "openNotificationSettings" -> { openNotificationSettings(); result.success(true) }
                    "openAppSettings" -> { openAppSettings(); result.success(true) }
                    "openAutostart" -> result.success(openAutostart())
                    "hasCompass" -> result.success(
                        (getSystemService(Context.SENSOR_SERVICE) as SensorManager).getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null,
                    )
                    "pickSound" -> pickSound(call.argument<String>("source") ?: "ringtone", result)
                    "saveFile" -> saveFile(call.argument<String>("name") ?: "backup.json", call.argument<String>("content") ?: "", result)
                    "openFile" -> openFile(result)
                    "updateCachePath" -> result.success(File(cacheDir, "updates").absolutePath)
                    "openUpdateInstaller" -> result.success(openUpdateInstaller(call.argument<String>("path")))
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("native_error", e.message, null)
            }
        }
        EventChannel(messenger, "salat_tracker/compass").setStreamHandler(CompassHandler(this))
    }

    private fun pkgUri() = Uri.parse("package:$packageName")

    private fun open(i: Intent): Boolean = try {
        startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: Exception) {
        false
    }

    @Suppress("DEPRECATION")
    private fun openUpdateInstaller(path: String?): String {
        if (path == null) return "wrongPackage"
        val updates = File(cacheDir, "updates").canonicalFile
        val apk = File(path).canonicalFile
        if (!apk.isFile || apk.extension != "apk" || !apk.path.startsWith(updates.path + File.separator)) {
            return "wrongPackage"
        }
        val candidate = packageManager.getPackageArchiveInfo(apk.path, 0) ?: return "wrongPackage"
        val installed = packageManager.getPackageInfo(packageName, 0)
        val newer = if (Build.VERSION.SDK_INT >= 28) {
            candidate.longVersionCode > installed.longVersionCode
        } else {
            candidate.versionCode > installed.versionCode
        }
        if (candidate.packageName != packageName || !newer) return "wrongPackage"
        if (Build.VERSION.SDK_INT >= 26 && !packageManager.canRequestPackageInstalls()) {
            return if (open(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, pkgUri()))) "permission" else "failed"
        }
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, "application/vnd.android.package-archive")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return if (open(intent)) "opened" else "failed"
    }

    // ---------------------------------------------------------------------
    // Permissions & system settings
    // ---------------------------------------------------------------------

    private fun permissions(): Map<String, Boolean> {
        val nm = getSystemService(NotificationManager::class.java)
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        val notifications = if (Build.VERSION.SDK_INT >= 33) {
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
        } else nm.areNotificationsEnabled()
        return mapOf(
            "notifications" to (notifications && nm.areNotificationsEnabled()),
            "exactAlarms" to AlarmScheduler.canExact(this),
            "battery" to pm.isIgnoringBatteryOptimizations(packageName),
            "fullScreen" to (Build.VERSION.SDK_INT < 34 || nm.canUseFullScreenIntent()),
        )
    }

    private fun requestNotifications(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            pendingResult = result
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), reqNotif)
        } else {
            result.success(getSystemService(NotificationManager::class.java).areNotificationsEnabled())
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == reqNotif) {
            pendingResult?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            pendingResult = null
            AlarmScheduler.ensureChannels(this)
        }
    }

    @Suppress("BatteryLife")
    private fun requestBattery() {
        val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
        if (pm.isIgnoringBatteryOptimizations(packageName)) {
            open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            return
        }
        if (!open(Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, pkgUri()))) {
            open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
        }
    }

    private fun openNotificationSettings() {
        val i = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        if (!open(i)) openAppSettings()
    }

    private fun openAppSettings() {
        open(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, pkgUri()))
    }

    /** Opens OEM "auto-start" managers that otherwise kill background alarms. */
    private fun openAutostart(): Boolean {
        val candidates = listOf(
            "com.miui.securitycenter" to "com.miui.permcenter.autostart.AutoStartManagementActivity",
            "com.coloros.safecenter" to "com.coloros.safecenter.permission.startup.StartupAppListActivity",
            "com.coloros.safecenter" to "com.coloros.safecenter.startupapp.StartupAppListActivity",
            "com.oplus.safecenter" to "com.oplus.safecenter.permission.startup.StartupAppListActivity",
            "com.oppo.safe" to "com.oppo.safe.permission.startup.StartupAppListActivity",
            "com.vivo.permissionmanager" to "com.vivo.permissionmanager.activity.BgStartUpManagerActivity",
            "com.iqoo.secure" to "com.iqoo.secure.ui.phoneoptimize.AddWhiteListActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            "com.huawei.systemmanager" to "com.huawei.systemmanager.optimize.process.ProtectActivity",
            "com.hihonor.systemmanager" to "com.hihonor.systemmanager.startupmgr.ui.StartupNormalAppListActivity",
            "com.samsung.android.lool" to "com.samsung.android.sm.battery.ui.BatteryActivity",
            "com.asus.mobilemanager" to "com.asus.mobilemanager.autostart.AutoStartActivity",
            "com.letv.android.letvsafe" to "com.letv.android.letvsafe.AutobootManageActivity",
            "com.transsion.phonemaster" to "com.itel.autobootmanager.activity.AutoBootMgrActivity",
        )
        for ((pkg, cls) in candidates) {
            try {
                startActivity(Intent().setComponent(ComponentName(pkg, cls)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (ignored: ActivityNotFoundException) {
            } catch (ignored: SecurityException) {
            } catch (ignored: Exception) {
            }
        }
        openAppSettings()
        return false
    }

    // ---------------------------------------------------------------------
    // Sound picker & file import/export (Storage Access Framework)
    // ---------------------------------------------------------------------

    private fun pickSound(source: String, result: MethodChannel.Result) {
        pendingResult = result
        if (source == "file") {
            val i = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("audio/*")
            startActivityForResult(i, reqAudioFile)
        } else {
            val i = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_ALL)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_SILENT, false)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_SHOW_DEFAULT, true)
                .putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "Choose alert sound")
            startActivityForResult(i, reqRingtone)
        }
    }

    private fun saveFile(name: String, content: String, result: MethodChannel.Result) {
        pendingResult = result
        pendingSaveContent = content
        val i = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/json")
            .putExtra(Intent.EXTRA_TITLE, name)
        startActivityForResult(i, reqSave)
    }

    private fun openFile(result: MethodChannel.Result) {
        pendingResult = result
        val i = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
            .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "application/octet-stream"))
        startActivityForResult(i, reqOpen)
    }

    private fun displayName(uri: Uri): String {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) return c.getString(0)
            }
        } catch (ignored: Exception) {
        }
        return "Custom sound"
    }

    @Deprecated("Uses startActivityForResult for broad API compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        val result = pendingResult
        if (requestCode !in listOf(reqRingtone, reqAudioFile, reqSave, reqOpen) || result == null) return
        pendingResult = null
        val ok = resultCode == RESULT_OK
        try {
            when (requestCode) {
                reqRingtone -> {
                    @Suppress("DEPRECATION")
                    val uri: Uri? = if (ok) data?.getParcelableExtra(RingtoneManager.EXTRA_RINGTONE_PICKED_URI) else null
                    if (uri == null) result.success(null) else {
                        val title = RingtoneManager.getRingtone(this, uri)?.getTitle(this) ?: "Ringtone"
                        result.success(mapOf("uri" to uri.toString(), "title" to title))
                    }
                }
                reqAudioFile -> {
                    val uri = if (ok) data?.data else null
                    if (uri == null) result.success(null) else {
                        try {
                            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        } catch (ignored: SecurityException) {
                        }
                        result.success(mapOf("uri" to uri.toString(), "title" to displayName(uri)))
                    }
                }
                reqSave -> {
                    val uri = if (ok) data?.data else null
                    val content = pendingSaveContent
                    pendingSaveContent = null
                    if (uri == null || content == null) result.success(false) else {
                        contentResolver.openOutputStream(uri, "wt")?.use { it.write(content.toByteArray(Charsets.UTF_8)) }
                        result.success(true)
                    }
                }
                reqOpen -> {
                    val uri = if (ok) data?.data else null
                    if (uri == null) result.success(null) else {
                        val text = contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) }
                        result.success(text)
                    }
                }
            }
        } catch (e: Exception) {
            result.error("file_error", e.message, null)
        }
    }
}

/** Streams a tilt-compensated compass heading from the fused rotation-vector sensor. */
private class CompassHandler(private val activity: MainActivity) : EventChannel.StreamHandler, SensorEventListener {
    private val sm = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null
    private var accuracy = 3
    private var declination = 0f
    private var last = 0L
    private val rot = FloatArray(9)
    private val remapped = FloatArray(9)
    private val orientation = FloatArray(3)

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
        // The sensor reports magnetic north; the Qibla bearing is from true north.
        declination = 0f
        val args = arguments as? Map<*, *>
        val lat = (args?.get("lat") as? Number)?.toFloat()
        val lng = (args?.get("lng") as? Number)?.toFloat()
        if (lat != null && lng != null) {
            try {
                declination = GeomagneticField(lat, lng, 0f, System.currentTimeMillis()).declination
            } catch (ignored: Exception) {
            }
        }
        val sensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
            ?: sm.getDefaultSensor(Sensor.TYPE_GEOMAGNETIC_ROTATION_VECTOR)
        if (sensor == null) {
            events?.error("no_sensor", "This device has no compass sensor", null)
            return
        }
        sm.registerListener(this, sensor, SensorManager.SENSOR_DELAY_UI)
        sm.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)?.let { sm.registerListener(this, it, SensorManager.SENSOR_DELAY_NORMAL) }
    }

    override fun onCancel(arguments: Any?) {
        sm.unregisterListener(this)
        sink = null
    }

    override fun onAccuracyChanged(sensor: Sensor?, acc: Int) {
        if (sensor?.type == Sensor.TYPE_MAGNETIC_FIELD) accuracy = acc
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_MAGNETIC_FIELD) return
        val now = System.currentTimeMillis()
        if (now - last < 40) return
        last = now
        SensorManager.getRotationMatrixFromVector(rot, event.values)
        @Suppress("DEPRECATION")
        val rotation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) activity.display?.rotation ?: Surface.ROTATION_0
        else activity.windowManager.defaultDisplay.rotation
        val (x, y) = when (rotation) {
            Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
            Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
            Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
            else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
        }
        SensorManager.remapCoordinateSystem(rot, x, y, remapped)
        SensorManager.getOrientation(remapped, orientation)
        var deg = (Math.toDegrees(orientation[0].toDouble()) + declination) % 360.0
        if (deg < 0) deg += 360.0
        sink?.success(mapOf("azimuth" to deg, "accuracy" to accuracy))
    }
}
