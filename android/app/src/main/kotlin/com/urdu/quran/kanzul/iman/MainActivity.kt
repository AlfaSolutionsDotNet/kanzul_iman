package com.urdu.quran.kanzul.iman

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.MediaStore
import android.util.Log
import androidx.core.content.FileProvider
import com.google.firebase.crashlytics.FirebaseCrashlytics
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

private const val SAVE_AYAH_POSTER_REQUEST = 703

class MainActivity : FlutterActivity() {
    private val worker = Executors.newSingleThreadExecutor()
    private val storage = lazy { QuranStore(applicationContext) }
    private val store by storage
    private lateinit var channel: MethodChannel
    private var pendingPosterSave: Pair<ByteArray, MethodChannel.Result>? = null
    private var player: MediaPlayer? = null
    private var recitationToken: Int? = null
    private var recitationPrepared = false
    private var recitationPaused = false
    private var tick: MediaPlayer? = null
    private val compass by lazy { QiblaCompass(this) }
    private val qiblaAR by lazy { QiblaAR(this, compass) }
    private val promotion by lazy { Promotion(applicationContext) }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        removeLegacyPrayerAlarms()
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kanzul_iman/platform")
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "kanzul_iman/compass")
            .setStreamHandler(compass)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "reportDartError" -> {
                    val error = call.argument<String>("error") ?: "Unhandled Dart error"
                    val stack = call.argument<String>("stack").orEmpty()
                    try {
                        val exception = IllegalStateException(error)
                        val frames = stack.lineSequence().mapNotNull(::dartStackFrame).toList()
                        if (frames.isNotEmpty()) exception.stackTrace = frames.toTypedArray()
                        FirebaseCrashlytics.getInstance().recordException(exception)
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("crashlytics", error.message, null)
                    }
                }
                "loadPrayerSettings" -> result.success(getPreferences(MODE_PRIVATE).getString("prayer", null))
                "savePrayerSettings" -> {
                    if (getPreferences(MODE_PRIVATE).edit().putString("prayer", call.argument<String>("settings")).commit()) {
                        result.success(null)
                    } else {
                        result.error("prayer", "Unable to save prayer settings", null)
                    }
                }
                "appIcon" -> result.success(currentAppIcon())
                "setAppIcon" -> {
                    try {
                        setAppIcon(requireNotNull(call.argument<String>("icon")))
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("app_icon", error.message, null)
                    }
                }
                "promotion" -> result.success(promotion.read())
                "refreshPromotion" -> promotion.refresh(result)
                "qiblaARSupported" -> qiblaAR.check(result)
                "openQiblaAR" -> qiblaAR.open(call, result)
                "shareAyahPoster" -> shareAyahPoster(call.argument<ByteArray>("png"), result)
                "saveAyahPoster" -> saveAyahPoster(call.argument<ByteArray>("png"), result)
                "play", "stop", "setRecitationPaused", "tick", "tasbihGoalHaptic", "share", "openLink", "requestLocation" -> {
                    try {
                        when (call.method) {
                            "play" -> play(
                                requireNotNull(call.argument<String>("url")),
                                requireNotNull(call.argument<Int>("token")),
                                call.argument<Boolean>("paused") == true,
                            )
                            "setRecitationPaused" -> setRecitationPaused(
                                requireNotNull(call.argument<Int>("token")),
                                call.argument<Boolean>("paused") == true,
                            )
                            "stop" -> stopAudio()
                            "tick" -> playTick()
                            "tasbihGoalHaptic" -> vibrateTasbihGoal()
                            "requestLocation" -> compass.requestLocation()
                            "share" -> startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                            }, null))
                            "openLink" -> startActivity(Intent(Intent.ACTION_VIEW,
                                Uri.parse(requireNotNull(call.argument<String>("url")))))
                        }
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("android_action", error.message, null)
                    }
                }
                "bootstrap", "verses", "searchCorpus", "verseLocation", "addBookmark", "deleteBookmark", "saveSetting",
                "saveLastRead", "setTasbih", "setTasbihStone", "saveQuickAccess", "saveAppLanguage",
                "saveAyahNote", "recitationDirectory" -> worker.execute {
                    try {
                        fun int(key: String) = requireNotNull(call.argument<Int>(key))
                        fun string(key: String) = requireNotNull(call.argument<String>(key))
                        val response = when (call.method) {
                            "bootstrap" -> store.bootstrap()
                            "verseLocation" -> store.verseLocation(int("id"))
                            "searchCorpus" -> store.verses(null, false, int("translation"))
                            "verses" -> store.verses(int("id"), call.argument<Boolean>("para") == true, int("translation"))
                            "addBookmark" -> store.addBookmark(int("id"), string("name"), string("verse"), string("translation"))
                            "deleteBookmark" -> {
                                val ayahId = call.argument<Int>("ayahId")
                                if (ayahId == null) store.deleteBookmark(int("id"))
                                else store.deleteBookmark(ayahId, byAyah = true)
                            }
                            "saveAyahNote" -> store.saveAyahNote(int("id"), string("body")).let { null }
                            "recitationDirectory" -> recitationDirectory.path
                            "saveSetting" -> store.saveSetting(string("key"), call.argument<Any>("value"))
                            "saveLastRead" -> store.saveLastRead(call.arguments as Map<*, *>)
                            "setTasbih" -> store.setTasbih(int("value"))
                            "setTasbihStone" -> {
                                store.setTasbihStone(string("value"))
                                null
                            }
                            "saveAppLanguage" -> store.saveAppLanguage(string("code")).let { null }
                            "saveQuickAccess" -> {
                                store.saveQuickAccess(requireNotNull(call.argument<List<Int>>("ids")))
                                null
                            }
                            else -> error("Unknown storage operation")
                        }
                        runOnUiThread { result.success(response) }
                    } catch (error: Exception) {
                        Log.e("KanzulIman", "Storage operation failed: ${call.method}", error)
                        runOnUiThread { result.error("reader_storage", "Could not access saved app data.", null) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private val launcherIcons = mapOf(
        "classic" to "SplashActivity",
        "parchment" to "LauncherParchment",
        "lavender" to "LauncherLavender",
        "midnight" to "LauncherMidnight",
    )

    private fun launcherComponent(name: String) = ComponentName(packageName, "$packageName.$name")

    private fun currentAppIcon(): String = launcherIcons.entries.firstOrNull { (key, name) ->
        when (packageManager.getComponentEnabledSetting(launcherComponent(name))) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> key == "classic"
            else -> false
        }
    }?.key ?: "classic"

    private fun setAppIcon(key: String) {
        val target = launcherComponent(requireNotNull(launcherIcons[key]))
        val settings = launcherIcons.values.map(::launcherComponent)
        val flags = PackageManager.DONT_KILL_APP
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.setComponentEnabledSettings(settings.map { component ->
                PackageManager.ComponentEnabledSetting(
                    component,
                    if (component == target) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    flags,
                )
            })
        } else {
            // Enable the new entry first so the app always has a launcher icon.
            packageManager.setComponentEnabledSetting(target, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, flags)
            settings.filter { it != target }.forEach { component ->
                packageManager.setComponentEnabledSetting(component, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, flags)
            }
        }
    }

    private fun shareAyahPoster(png: ByteArray?, result: MethodChannel.Result) {
        if (png == null || png.isEmpty()) {
            result.error("share_poster", "Could not open the poster.", null)
            return
        }
        worker.execute {
            try {
                val directory = File(cacheDir, "ayah-posters")
                check(directory.isDirectory || directory.mkdirs())
                val cutoff = System.currentTimeMillis() - 24 * 60 * 60 * 1000L
                directory.listFiles()?.forEach { if (it.lastModified() < cutoff) it.delete() }
                val poster = File.createTempFile("Kanzul-Iman-", ".png", directory)
                poster.writeBytes(png)
                val uri = FileProvider.getUriForFile(this, "$packageName.ayah-posters", poster)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    clipData = ClipData.newRawUri("Kanzul Iman", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                runOnUiThread {
                    try {
                        check(!isFinishing && !isDestroyed)
                        startActivity(Intent.createChooser(intent, null))
                        result.success(null)
                    } catch (error: Exception) {
                        result.error("share_poster", error.message, null)
                    }
                }
            } catch (error: Exception) {
                runOnUiThread { result.error("share_poster", error.message, null) }
            }
        }
    }

    private val recitationDirectory: File get() = File(noBackupFilesDir, "recitation")

    private fun saveAyahPoster(png: ByteArray?, result: MethodChannel.Result) {
        if (png == null || png.isEmpty()) {
            result.error("save_poster", "Could not open the poster.", null)
            return
        }
        val filename = "Kanzul-Iman-Ayah-${System.currentTimeMillis()}.png"
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            if (pendingPosterSave != null) {
                result.error("save_poster", "A poster is already being saved.", null)
                return
            }
            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "image/png"
                putExtra(Intent.EXTRA_TITLE, filename)
            }
            try {
                pendingPosterSave = png to result
                startActivityForResult(intent, SAVE_AYAH_POSTER_REQUEST)
            } catch (error: Exception) {
                pendingPosterSave = null
                result.error("save_poster", error.message, null)
            }
            return
        }

        worker.execute {
            var file: Uri? = null
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, filename)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Kanzul Iman")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                file = checkNotNull(contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values))
                writePoster(file, png)
                val complete = ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }
                check(contentResolver.update(file, complete, null, null) > 0)
                runOnUiThread { result.success(true) }
            } catch (error: Exception) {
                file?.let { runCatching { contentResolver.delete(it, null, null) } }
                runOnUiThread { result.error("save_poster", error.message, null) }
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_AYAH_POSTER_REQUEST) return
        val (png, result) = pendingPosterSave ?: return
        pendingPosterSave = null
        val file = data?.data
        if (resultCode != RESULT_OK || file == null) {
            result.success(false)
            return
        }
        worker.execute {
            try {
                writePoster(file, png)
                runOnUiThread { result.success(true) }
            } catch (error: Exception) {
                runOnUiThread { result.error("save_poster", error.message, null) }
            }
        }
    }

    private fun writePoster(uri: Uri, png: ByteArray) {
        checkNotNull(contentResolver.openOutputStream(uri, "w")).use { it.write(png) }
    }

    private fun play(url: String, token: Int, paused: Boolean) {
        val uri = Uri.parse(url)
        val local = if (uri.scheme == "file") {
            File(requireNotNull(uri.path)).canonicalFile.also {
                require(it.path.startsWith(recitationDirectory.canonicalPath + File.separator) &&
                    it.extension == "mp3" && it.isFile)
            }
        } else {
            require(uri.scheme == "https")
            null
        }
        stopAudio()
        val nextPlayer = MediaPlayer()
        player = nextPlayer
        recitationToken = token
        recitationPaused = paused
        try {
            nextPlayer.setAudioAttributes(AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH).build())
            if (local == null) {
                nextPlayer.setDataSource(this, uri)
            } else {
                nextPlayer.setDataSource(local.path)
            }
            nextPlayer.setOnPreparedListener {
                if (player === it) {
                    recitationPrepared = true
                    if (!recitationPaused) startRecitation(it, token)
                }
            }
            nextPlayer.setOnCompletionListener {
                if (player === it) {
                    stopAudio()
                    channel.invokeMethod("audioStatus", mapOf("token" to token, "state" to "ended"))
                }
            }
            nextPlayer.setOnErrorListener { failed, _, _ ->
                if (player === failed) {
                    stopAudio()
                    channel.invokeMethod("audioStatus", mapOf("token" to token, "state" to "error"))
                }
                true
            }
            nextPlayer.prepareAsync()
        } catch (error: Exception) {
            stopAudio()
            throw error
        }
    }

    private fun setRecitationPaused(token: Int, paused: Boolean) {
        val current = player ?: return
        if (recitationToken != token) return
        recitationPaused = paused
        if (!recitationPrepared) return
        if (paused) {
            if (current.isPlaying) current.pause()
        } else {
            startRecitation(current, token)
        }
    }

    private fun startRecitation(current: MediaPlayer, token: Int) {
        try {
            current.start()
            channel.invokeMethod("audioStatus", mapOf("token" to token, "state" to "playing"))
        } catch (_: IllegalStateException) {
            stopAudio()
            channel.invokeMethod("audioStatus", mapOf("token" to token, "state" to "error"))
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grants: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grants)
        if (requestCode == QiblaCompass.REQUEST_LOCATION) compass.refreshLocation()
        if (requestCode == QiblaAR.REQUEST_CAMERA) {
            qiblaAR.permissionResult(grants.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED)
        }
    }

    private fun removeLegacyPrayerAlarms() {
        val storage = "prayer_alarms"
        if (!getSharedPreferences(storage, MODE_PRIVATE).contains("pending")) return

        val alarms = getSystemService(AlarmManager::class.java)
        val notifications = getSystemService(NotificationManager::class.java)
        val oldReceiver = Intent("com.urdu.quran.kanzul.iman.PRAYER_ALARM")
            .setClassName(packageName, "$packageName.PrayerAlarm")
        // Match only the request codes reserved for prayer reminders.
        for (id in 6100 until 6160) {
            PendingIntent.getBroadcast(this, id, oldReceiver,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let { pending ->
                alarms.cancel(pending)
                pending.cancel()
            }
            notifications.cancel(id)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            notifications.deleteNotificationChannel("prayer_adhan_v1")
        }
        deleteSharedPreferences(storage)
    }

    override fun onResume() {
        super.onResume()
        compass.resume()
    }

    override fun onPause() {
        qiblaAR.close()
        compass.pause()
        super.onPause()
    }

    private fun stopAudio() {
        player?.release()
        player = null
        recitationToken = null
        recitationPrepared = false
        recitationPaused = false
    }

    private val dartFrame = Regex("""^#\d+\s+(.+?)\s+\((.*?):(\d+)(?::\d+)?\)$""")

    private fun dartStackFrame(line: String): StackTraceElement? {
        val match = dartFrame.matchEntire(line.trim()) ?: return null
        val (function, file, lineNumber) = match.destructured
        return StackTraceElement(file, function, file, lineNumber.toIntOrNull() ?: -1)
    }

    @Suppress("DEPRECATION")
    private fun vibrateTasbihGoal() {
        val vibrator = getSystemService(Vibrator::class.java) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            vibrator.vibrate(VibrationEffect.createOneShot(600L, VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            vibrator.vibrate(600L)
        }
    }

    private fun playTick() {
        val sound = tick ?: assets.openFd("tick.mp3").use { source ->
            MediaPlayer().apply {
                setDataSource(source.fileDescriptor, source.startOffset, source.length)
                prepare()
                tick = this
            }
        }
        sound.seekTo(0)
        sound.start()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "kanzul_iman/compass")
            .setStreamHandler(null)
        compass.onCancel(null)
        channel.setMethodCallHandler(null)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onDestroy() {
        pendingPosterSave?.second?.success(false)
        pendingPosterSave = null
        worker.execute { if (storage.isInitialized()) store.close() }
        worker.shutdown()
        stopAudio()
        tick?.release()
        super.onDestroy()
    }
}
