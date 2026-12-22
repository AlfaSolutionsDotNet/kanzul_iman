package com.urdu.quran.kanzul.iman

import android.Manifest
import android.app.Activity
import android.app.Dialog
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.location.Location
import android.opengl.GLES11Ext
import android.opengl.GLES20 as GL
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.Build
import android.os.SystemClock
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.WindowInsets
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.TextView
import com.google.ar.core.ArCoreApk
import com.google.ar.core.Coordinates2d
import com.google.ar.core.Session
import com.google.ar.core.TrackingState
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

internal class QiblaAR(private val host: Activity, private val compass: QiblaCompass) {
    private var dialog: Dialog? = null
    private var permissionContinuation: ((Boolean) -> Unit)? = null
    private var requestedInstallation = false

    fun check(result: MethodChannel.Result) {
        if (!compass.hasSensors() || !host.packageManager.hasSystemFeature(PackageManager.FEATURE_CAMERA)) {
            result.success(false)
            return
        }
        ArCoreApk.getInstance().checkAvailabilityAsync(host) { result.success(it.isSupported) }
    }

    fun open(call: MethodCall, result: MethodChannel.Result) {
        val bearing = call.argument<Double>("bearing")
        val latitude = call.argument<Double>("latitude")
        val longitude = call.argument<Double>("longitude")
        if (bearing == null || bearing !in 0.0..<360.0 ||
            latitude == null || latitude !in -90.0..90.0 ||
            longitude == null || longitude !in -180.0..180.0 ||
            dialog != null || permissionContinuation != null
        ) {
            result.success("unavailable")
            return
        }
        val origin = Location("Qibla reference").apply {
            this.latitude = latitude
            this.longitude = longitude
        }
        if (!compass.hasRecentOrigin(origin)) {
            result.success("uncertain")
            return
        }
        val language = call.argument<String>("language") ?: "en"
        val haptics = call.argument<Boolean>("haptics") == true
        val start: (Boolean) -> Unit = { granted ->
            if (!granted) result.success("denied")
            else start(origin, bearing, language, haptics, result)
        }
        if (host.checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            start(true)
        } else {
            permissionContinuation = start
            host.requestPermissions(arrayOf(Manifest.permission.CAMERA), REQUEST_CAMERA)
        }
    }

    fun permissionResult(granted: Boolean) {
        val continuation = permissionContinuation
        permissionContinuation = null
        continuation?.invoke(granted)
    }

    fun close() {
        dialog?.dismiss()
    }

    private fun start(
        origin: Location, bearing: Double, language: String, haptics: Boolean,
        result: MethodChannel.Result,
    ) {
        var created: Session? = null
        try {
            val apk = ArCoreApk.getInstance()
            if (host.isFinishing || host.isDestroyed || !apk.checkAvailability(host).isSupported) {
                result.success("unavailable")
                return
            }
            if (apk.requestInstall(host, !requestedInstallation) == ArCoreApk.InstallStatus.INSTALL_REQUESTED) {
                requestedInstallation = true
                result.success("installing")
                return
            }
            val session = Session(host)
            created = session
            session.resume()
            show(session, origin, bearing, language, haptics)
            result.success(null)
        } catch (_: Exception) {
            created?.close()
            result.success("unavailable")
        }
    }

    private fun show(
        session: Session, origin: Location, bearing: Double, language: String, haptics: Boolean,
    ) {
        val window = Dialog(host, android.R.style.Theme_Material_NoActionBar)
        val content = FrameLayout(host)
        val surface = GLSurfaceView(host)
        val copy = ARCopy(language)
        val status = TextView(host).apply {
            gravity = Gravity.CENTER
            text = copy.loading
            textSize = 17f
            setTextColor(Color.WHITE)
            background = scrim()
            accessibilityLiveRegion = android.view.View.ACCESSIBILITY_LIVE_REGION_POLITE
            setPadding(dp(12), dp(12), dp(12), dp(12))
        }
        surface.setEGLContextClientVersion(2)
        surface.setEGLConfigChooser(8, 8, 8, 8, 16, 0)
        surface.setRenderer(QiblaRenderer(
            session,
            rotation = { surface.display?.rotation ?: 0 },
            bearing = bearing,
            trueCameraHeading = { compass.trustedCameraHeading(origin) },
            renderStatus = { guidance ->
                status.post {
                    if (dialog !== window) return@post
                    val next = copy.status(guidance)
                    if (status.text != next) {
                        status.text = next
                        if (haptics && guidance == Guidance.Aligned) {
                            status.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                        }
                    }
                }
            },
        ))
        content.addView(surface, FrameLayout.LayoutParams(-1, -1))
        val close = Button(host).apply {
            text = copy.compass
            minHeight = dp(48)
            setOnClickListener { window.dismiss() }
        }
        val closeLayout = FrameLayout.LayoutParams(-2, -2, Gravity.TOP or Gravity.START)
        val statusLayout = FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM)
        content.addView(close, closeLayout)
        content.addView(status, statusLayout)
        content.setOnApplyWindowInsetsListener { _, insets ->
            @Suppress("DEPRECATION")
            val safe = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                android.graphics.Rect(bars.left, bars.top, bars.right, bars.bottom)
            } else {
                android.graphics.Rect(
                    insets.systemWindowInsetLeft, insets.systemWindowInsetTop,
                    insets.systemWindowInsetRight, insets.systemWindowInsetBottom,
                )
            }
            closeLayout.setMargins(safe.left + dp(16), safe.top + dp(12), safe.right + dp(16), 0)
            statusLayout.setMargins(safe.left + dp(20), 0, safe.right + dp(20), safe.bottom + dp(22))
            content.requestLayout()
            insets
        }
        window.setContentView(content)
        window.window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        window.setOnDismissListener {
            dialog = null
            surface.onPause()
            session.pause()
            // ARCore close can release large native allocations.
            Thread { session.close() }.start()
        }
        dialog = window
        window.show()
        window.window?.setLayout(-1, -1)
    }

    private fun dp(value: Int) = (value * host.resources.displayMetrics.density).toInt()
    private fun scrim() = GradientDrawable().apply {
        cornerRadius = dp(14).toFloat()
        setColor(0xc4000000.toInt())
    }

    companion object { const val REQUEST_CAMERA = 702 }
}

private class ARCopy(private val language: String) {
    private fun tr(en: String, ar: String, ur: String) = when (language) { "ar" -> ar; "ur" -> ur; else -> en }
    val loading = tr("Finding your direction", "جارٍ تحديد الاتجاه", "آپ کی سمت معلوم کی جا رہی ہے")
    val compass = tr("Compass", "البوصلة", "قبلہ نما")

    fun status(guidance: Guidance): String = when (guidance) {
        Guidance.Uncertain -> tr("Direction uncertain • steady the phone or use the compass",
            "الاتجاه غير مؤكد • ثبّت الهاتف أو استخدم البوصلة",
            "سمت غیر یقینی ہے • فون ساکن رکھیں یا قبلہ نما استعمال کریں")
        Guidance.Aligned -> tr("Facing Qibla", "أنت باتجاه القبلة", "آپ کا رخ قبلے کی طرف ہے")
        is Guidance.Turn -> {
            val distance = abs(guidance.angle)
            when {
                distance <= 3 -> tr("Hold still • good signal", "اثبت الهاتف • إشارة جيدة", "فون ساکن رکھیں • اچھا سگنل")
                guidance.angle > 0 -> tr("Turn right $distance°", "استدر يمينًا $distance°", "$distance° دائیں مڑیں")
                else -> tr("Turn left $distance°", "استدر يسارًا $distance°", "$distance° بائیں مڑیں")
            }
        }
    }
}

private sealed interface Guidance {
    data object Uncertain : Guidance
    data object Aligned : Guidance
    data class Turn(val angle: Int) : Guidance
}

private class QiblaRenderer(
    private val session: Session,
    private val rotation: () -> Int,
    private val bearing: Double,
    private val trueCameraHeading: () -> Double?,
    private val renderStatus: (Guidance) -> Unit,
) : GLSurfaceView.Renderer {
    private val quad = buffer(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
    private val textureCoordinates = buffer(FloatArray(8))
    private val projection = FloatArray(16)
    private val view = FloatArray(16)
    private val viewProjection = FloatArray(16)
    private val model = FloatArray(16)
    private val mvp = FloatArray(16)
    private val cube = buffer(floatArrayOf(
        -1f,-1f, 1f,   1f,-1f, 1f,   -1f, 1f, 1f,   1f, 1f, 1f,
         1f,-1f,-1f,  -1f,-1f,-1f,    1f, 1f,-1f,  -1f, 1f,-1f,
        -1f,-1f,-1f,  -1f,-1f, 1f,   -1f, 1f,-1f,  -1f, 1f, 1f,
         1f,-1f, 1f,   1f,-1f,-1f,    1f, 1f, 1f,   1f, 1f,-1f,
        -1f, 1f, 1f,   1f, 1f, 1f,   -1f, 1f,-1f,   1f, 1f,-1f,
        -1f,-1f,-1f,   1f,-1f,-1f,   -1f,-1f, 1f,   1f,-1f, 1f,
    ))
    private var texture = 0
    private var cameraProgram = 0
    private var markerProgram = 0
    private var width = 0
    private var height = 0
    private var displayRotation = -1
    private var needsTextureCoordinates = true
    private var lastFrameTimestamp = 0L
    private var lastFrameReceived = 0L
    private var headingOffset: Double? = null
    private var trustedSince = 0L
    private var alignedSince = 0L
    private var lastStatus: Guidance? = null
    private var failed = false

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        try {
            val textures = IntArray(1)
            GL.glGenTextures(1, textures, 0)
            texture = textures[0]
            val target = GLES11Ext.GL_TEXTURE_EXTERNAL_OES
            GL.glBindTexture(target, texture)
            GL.glTexParameteri(target, GL.GL_TEXTURE_WRAP_S, GL.GL_CLAMP_TO_EDGE)
            GL.glTexParameteri(target, GL.GL_TEXTURE_WRAP_T, GL.GL_CLAMP_TO_EDGE)
            GL.glTexParameteri(target, GL.GL_TEXTURE_MIN_FILTER, GL.GL_LINEAR)
            GL.glTexParameteri(target, GL.GL_TEXTURE_MAG_FILTER, GL.GL_LINEAR)
            session.setCameraTextureName(texture)
            cameraProgram = program(
                "attribute vec2 p; attribute vec2 uv; varying vec2 v; void main(){ v=uv;gl_Position=vec4(p,0.,1.); }",
                "#extension GL_OES_EGL_image_external : require\n" +
                    "precision mediump float; uniform samplerExternalOES camera; varying vec2 v;" +
                    "void main(){ gl_FragColor=texture2D(camera,v); }",
            )
            markerProgram = program(
                "attribute vec3 p; uniform mat4 mvp; void main(){ gl_Position=mvp*vec4(p,1.); }",
                "precision mediump float; uniform vec4 color; void main(){ gl_FragColor=color; }",
            )
        } catch (_: Exception) {
            failed = true
            update(Guidance.Uncertain)
        }
    }

    override fun onSurfaceChanged(gl: GL10?, w: Int, h: Int) {
        width = w
        height = h
        displayRotation = -1
        needsTextureCoordinates = true
        GL.glViewport(0, 0, w, h)
    }

    override fun onDrawFrame(gl: GL10?) {
        GL.glClear(GL.GL_COLOR_BUFFER_BIT or GL.GL_DEPTH_BUFFER_BIT)
        if (failed || width <= 0 || height <= 0) return
        try {
            val currentRotation = rotation()
            if (currentRotation != displayRotation) {
                session.setDisplayGeometry(currentRotation, width, height)
                displayRotation = currentRotation
                resetConfidence()
            }
            val frame = session.update()
            if (frame.timestamp == 0L) return
            if (frame.timestamp != lastFrameTimestamp) {
                lastFrameTimestamp = frame.timestamp
                lastFrameReceived = SystemClock.elapsedRealtime()
            }
            if (frame.hasDisplayGeometryChanged() || needsTextureCoordinates) {
                quad.position(0)
                textureCoordinates.position(0)
                frame.transformCoordinates2d(Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES, quad,
                    Coordinates2d.TEXTURE_NORMALIZED, textureCoordinates)
                needsTextureCoordinates = false
            }
            drawCamera()
            val camera = frame.camera
            val heading = trueCameraHeading()
            if (camera.trackingState != TrackingState.TRACKING ||
                SystemClock.elapsedRealtime() - lastFrameReceived > 500 || heading == null
            ) {
                resetConfidence()
                return
            }
            // The physical pose keeps the rear optical axis independent of display rotation.
            val pose = camera.pose
            val forward = pose.getTransformedAxis(2, -1f)
            if (hypot(forward[0], forward[2]) < .35f) {
                resetConfidence()
                return
            }
            val localAzimuth = Math.toDegrees(atan2(forward[0].toDouble(), -forward[2].toDouble()))
            val measuredOffset = difference(heading, localAzimuth)
            val previous = headingOffset
            if (previous == null || abs(difference(measuredOffset, previous)) > 3) {
                headingOffset = measuredOffset
                trustedSince = frame.timestamp
                alignedSince = 0
                update(Guidance.Uncertain)
                return
            }
            if (frame.timestamp - trustedSince < 350_000_000L) return

            val direction = Math.toRadians(bearing - previous)
            val distance = 5f
            val x = pose.tx() + sin(direction).toFloat() * distance
            val z = pose.tz() - cos(direction).toFloat() * distance
            camera.getProjectionMatrix(projection, 0, .1f, 30f)
            camera.getViewMatrix(view, 0)
            Matrix.multiplyMM(viewProjection, 0, projection, 0, view, 0)
            drawBox(x, pose.ty() - .25f, z, previous, .47f, .525f, .4f, false)
            drawBox(x, pose.ty(), z, previous, .473f, .035f, .403f, true)
            val delta = difference(bearing, localAzimuth + previous)
            if (abs(delta) <= 3 && abs(difference(bearing, heading)) <= 3) {
                if (alignedSince == 0L) alignedSince = frame.timestamp
                if (frame.timestamp - alignedSince >= 1_000_000_000L) {
                    update(Guidance.Aligned)
                    return
                }
            } else {
                alignedSince = 0
            }
            update(Guidance.Turn(delta.toInt()))
        } catch (_: Exception) {
            failed = true
            resetConfidence()
        }
    }

    private fun drawCamera() {
        GL.glDisable(GL.GL_DEPTH_TEST)
        GL.glUseProgram(cameraProgram)
        GL.glActiveTexture(GL.GL_TEXTURE0)
        GL.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, texture)
        GL.glUniform1i(GL.glGetUniformLocation(cameraProgram, "camera"), 0)
        val p = attribute(cameraProgram, "p", 2, quad)
        val uv = attribute(cameraProgram, "uv", 2, textureCoordinates)
        GL.glDrawArrays(GL.GL_TRIANGLE_STRIP, 0, 4)
        GL.glDisableVertexAttribArray(p)
        GL.glDisableVertexAttribArray(uv)
    }

    private fun drawBox(x: Float, y: Float, z: Float, angle: Double,
                        w: Float, h: Float, d: Float, gold: Boolean) {
        GL.glEnable(GL.GL_DEPTH_TEST)
        GL.glUseProgram(markerProgram)
        Matrix.setIdentityM(model, 0)
        Matrix.translateM(model, 0, x, y, z)
        Matrix.rotateM(model, 0, angle.toFloat(), 0f, 1f, 0f)
        Matrix.scaleM(model, 0, w, h, d)
        Matrix.multiplyMM(mvp, 0, viewProjection, 0, model, 0)
        GL.glUniformMatrix4fv(GL.glGetUniformLocation(markerProgram, "mvp"), 1, false, mvp, 0)
        val p = attribute(markerProgram, "p", 3, cube)
        val color = GL.glGetUniformLocation(markerProgram, "color")
        for (face in 0..5) {
            val light = when (face) { 2, 4 -> 1f; 0, 1 -> .8f; else -> .65f }
            if (gold) GL.glUniform4f(color, .78f * light, .59f * light, .28f * light, 1f)
            else GL.glUniform4f(color, .15f * light, .14f * light, .13f * light, 1f)
            GL.glDrawArrays(GL.GL_TRIANGLE_STRIP, face * 4, 4)
        }
        GL.glDisableVertexAttribArray(p)
    }

    private fun resetConfidence() {
        headingOffset = null
        alignedSince = 0
        update(Guidance.Uncertain)
    }

    private fun update(next: Guidance) {
        if (lastStatus == next) return
        lastStatus = next
        renderStatus(next)
    }

    private fun difference(first: Double, second: Double) = (first - second + 900) % 360 - 180

    private fun attribute(program: Int, name: String, size: Int, data: FloatBuffer): Int {
        data.position(0)
        val location = GL.glGetAttribLocation(program, name)
        GL.glEnableVertexAttribArray(location)
        GL.glVertexAttribPointer(location, size, GL.GL_FLOAT, false, 0, data)
        return location
    }

    private fun program(vertex: String, fragment: String): Int {
        fun compile(type: Int, source: String): Int {
            val shader = GL.glCreateShader(type)
            GL.glShaderSource(shader, source)
            GL.glCompileShader(shader)
            val status = IntArray(1)
            GL.glGetShaderiv(shader, GL.GL_COMPILE_STATUS, status, 0)
            check(status[0] == GL.GL_TRUE)
            return shader
        }
        val vertexShader = compile(GL.GL_VERTEX_SHADER, vertex)
        val fragmentShader = compile(GL.GL_FRAGMENT_SHADER, fragment)
        val result = GL.glCreateProgram()
        GL.glAttachShader(result, vertexShader)
        GL.glAttachShader(result, fragmentShader)
        GL.glLinkProgram(result)
        GL.glDeleteShader(vertexShader)
        GL.glDeleteShader(fragmentShader)
        val status = IntArray(1)
        GL.glGetProgramiv(result, GL.GL_LINK_STATUS, status, 0)
        check(status[0] == GL.GL_TRUE)
        return result
    }

    private fun buffer(values: FloatArray): FloatBuffer =
        ByteBuffer.allocateDirect(values.size * Float.SIZE_BYTES).order(ByteOrder.nativeOrder())
            .asFloatBuffer().apply { put(values); position(0) }
}
