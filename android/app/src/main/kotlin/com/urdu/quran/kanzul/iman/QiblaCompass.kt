package com.urdu.quran.kanzul.iman

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Looper
import android.os.SystemClock
import android.view.Surface
import io.flutter.plugin.common.EventChannel
import kotlin.math.atan2
import kotlin.math.hypot

internal class QiblaCompass(private val activity: Activity) :
    EventChannel.StreamHandler, SensorEventListener {
    private val sensors = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val locations = activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager
    private val rotation = FloatArray(9)
    private var output: EventChannel.EventSink? = null
    private var location: Location? = null
    private var declination = 0.0
    private var heading: Double? = null
    private var accuracy: Double? = null
    private var headingTime: Long? = null
    private var sensorAccuracy: Int? = null
    private var lastPublish = 0L
    private var available = false

    data class CameraReading(
        val azimuth: Double, val accuracy: Double, val timestamp: Long, val fix: Location,
    )

    @Volatile private var cameraReading: CameraReading? = null

    fun hasSensors() = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR) != null

    fun trustedCameraHeading(origin: Location): Double? {
        val sample = cameraReading ?: return null
        val now = SystemClock.elapsedRealtimeNanos()
        return sample.azimuth.takeIf {
            sample.accuracy <= 5 && now - sample.timestamp in 0L..500_000_000L &&
                now - sample.fix.elapsedRealtimeNanos in 0L..120_000_000_000L &&
                sample.fix.accuracy <= 100 && sample.fix.distanceTo(origin) <= 30
        }
    }

    fun hasRecentOrigin(origin: Location): Boolean {
        val fix = location ?: return false
        val age = SystemClock.elapsedRealtimeNanos() - fix.elapsedRealtimeNanos
        return age in 0L..120_000_000_000L && fix.distanceTo(origin) <= maxOf(30f, fix.accuracy)
    }
    private var locationState = "permission"
    private var resumed = false
    private var permissionRequested = false
    private val listener = object : LocationListener {
        override fun onLocationChanged(fix: Location) = acceptLocation(fix)
        override fun onProviderEnabled(provider: String) = refreshLocation()
        override fun onProviderDisabled(provider: String) = refreshLocation()
        @Deprecated("Legacy Android callback")
        override fun onStatusChanged(provider: String?, status: Int, extras: android.os.Bundle?) = Unit
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        output = events
        resume()
    }

    fun resume() {
        if (output == null || resumed) return
        resumed = true
        val sensor = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        available = sensor != null && sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_UI)
        refreshLocation()
    }

    override fun onCancel(arguments: Any?) {
        output = null
        pause()
    }

    fun pause() {
        resumed = false
        sensors.unregisterListener(this)
        locations.removeUpdates(listener)
        heading = null
        cameraReading = null
        headingTime = null
        sensorAccuracy = null
        accuracy = null
        location = null
        publish()
    }

    private fun granted(permission: String) =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    fun requestLocation() {
        if (!granted(Manifest.permission.ACCESS_COARSE_LOCATION)) {
            if (permissionRequested &&
                !activity.shouldShowRequestPermissionRationale(Manifest.permission.ACCESS_COARSE_LOCATION)
            ) {
                activity.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", activity.packageName, null)))
                return
            }
            permissionRequested = true
            activity.requestPermissions(
                arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION),
                REQUEST_LOCATION,
            )
        } else if (locationState == "disabled") {
            activity.startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
        } else {
            refreshLocation()
        }
    }

    @Suppress("MissingPermission")
    fun refreshLocation() {
        if (!resumed) return
        locations.removeUpdates(listener)
        if (!granted(Manifest.permission.ACCESS_COARSE_LOCATION)) {
            location = null
            locationState = if (permissionRequested) "denied" else "permission"
            publish()
            return
        }
        val fine = granted(Manifest.permission.ACCESS_FINE_LOCATION)
        try {
            val providers = locations.getProviders(true).filter {
                it == LocationManager.NETWORK_PROVIDER || (fine && it == LocationManager.GPS_PROVIDER)
            }
            locationState = if (providers.isEmpty()) "disabled" else "searching"
            if (providers.isEmpty()) location = null
            for (provider in providers) {
                locations.getLastKnownLocation(provider)?.let(::acceptLocation)
                locations.requestLocationUpdates(provider, 2000L, 0f, listener, Looper.getMainLooper())
            }
        } catch (_: SecurityException) {
            location = null
            locationState = "permission"
        }
        publish()
    }

    private fun acceptLocation(fix: Location) {
        val age = SystemClock.elapsedRealtimeNanos() - fix.elapsedRealtimeNanos
        if (age !in 0L..120_000_000_000L || !fix.hasAccuracy() || !fix.accuracy.isFinite()) return
        val current = location
        if (current != null &&
            (fix.elapsedRealtimeNanos < current.elapsedRealtimeNanos ||
                (fix.elapsedRealtimeNanos - current.elapsedRealtimeNanos < 20_000_000_000L &&
                    fix.accuracy > current.accuracy * 2))
        ) return
        location = fix
        declination = GeomagneticField(fix.latitude.toFloat(), fix.longitude.toFloat(),
            fix.altitude.toFloat(), System.currentTimeMillis()).declination.toDouble()
        locationState = "available"
        publish()
    }

    @Suppress("DEPRECATION")
    override fun onSensorChanged(event: SensorEvent) {
        val now = SystemClock.elapsedRealtime()
        if (now - lastPublish < 100) return
        lastPublish = now
        SensorManager.getRotationMatrixFromVector(rotation, event.values)
        // Project the current screen's top edge into the east/north plane.
        val (east, north) = when (activity.windowManager.defaultDisplay.rotation) {
            Surface.ROTATION_90 -> rotation[0] to rotation[3]
            Surface.ROTATION_180 -> -rotation[1] to -rotation[4]
            Surface.ROTATION_270 -> -rotation[0] to -rotation[3]
            else -> rotation[1] to rotation[4]
        }
        val fix = location
        sensorAccuracy = event.accuracy
        heading = if (fix != null && hypot(east, north) >= .35f &&
            event.accuracy != SensorManager.SENSOR_STATUS_UNRELIABLE
        ) {
            (Math.toDegrees(atan2(east.toDouble(), north.toDouble())) + declination + 360) % 360
        } else null
        headingTime = System.currentTimeMillis() - (SystemClock.elapsedRealtimeNanos() - event.timestamp) / 1_000_000
        accuracy = event.values.getOrNull(4)?.takeIf { it.isFinite() && it >= 0 }
            ?.let { Math.toDegrees(it.toDouble()) }
        // The camera points along -Z in device coordinates, independent of display rotation.
        val cameraEast = -rotation[2]
        val cameraNorth = -rotation[5]
        val uncertainty = accuracy
        cameraReading = if (fix != null && uncertainty != null &&
            event.accuracy != SensorManager.SENSOR_STATUS_UNRELIABLE &&
            hypot(cameraEast, cameraNorth) >= .35f
        ) {
            CameraReading(
                (Math.toDegrees(atan2(cameraEast.toDouble(), cameraNorth.toDouble())) +
                    declination + 360) % 360,
                uncertainty, event.timestamp, fix,
            )
        } else null
        publish()
    }

    private fun publish() {
        val fix = location
        val now = System.currentTimeMillis()
        output?.success(mapOf(
            "latitude" to fix?.latitude,
            "longitude" to fix?.longitude,
            "locationAccuracy" to fix?.accuracy,
            "locationTime" to fix?.let {
                now - (SystemClock.elapsedRealtimeNanos() - it.elapsedRealtimeNanos) / 1_000_000
            },
            "locationState" to locationState,
            "headingAvailable" to available,
            "heading" to heading,
            "headingAccuracy" to accuracy,
            "headingNeedsCalibration" to sensorAccuracy?.let { it == SensorManager.SENSOR_STATUS_ACCURACY_LOW || it == SensorManager.SENSOR_STATUS_UNRELIABLE },
            "headingTime" to headingTime,
        ))
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        sensorAccuracy = accuracy
        if (accuracy == SensorManager.SENSOR_STATUS_UNRELIABLE) {
            this.accuracy = null
            cameraReading = null
            heading = null
            publish()
        }
    }

    companion object {
        const val REQUEST_LOCATION = 701
    }
}
