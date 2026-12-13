package com.example.flutter_application_1

import android.Manifest
import android.content.Intent
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import io.flutter.FlutterInjector
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

class MainActivity : AudioServiceActivity() {
    companion object {
        private var concertListenerEngine: WeakReference<FlutterEngine>? = null
    }

    private var pdfPages: PdfPageChannel? = null
    private var reminderChannel: MethodChannel? = null
    private var scheduleWidgetChannel: MethodChannel? = null
    private var permissionResult: MethodChannel.Result? = null
    private val notificationRequest = 713
    private var listeningForConcerts = false
    private val pianoStreamLimit = 16
    private val pianoHandler = Handler(Looper.getMainLooper())
    private val releaseIdlePiano = Runnable { releasePiano() }
    private val pianoStreams = ArrayDeque<Int>()
    private var pianoPool: SoundPool? = null
    private var pianoLoad: MethodChannel.Result? = null
    private val pianoSamples = mutableMapOf<Int, Int>()
    private val pianoQueue = ArrayDeque<Int>()
    private val pianoDecoding = mutableMapOf<Int, Int>()
    private val pianoFirstKeys = mutableSetOf<Int>()
    private val waitingTouches = mutableMapOf<Int, Pair<Int, Float>>()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pdfPages = PdfPageChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        configureReminders(flutterEngine)
        scheduleWidgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "accord/schedule_widget")
        scheduleWidgetChannel?.setMethodCallHandler { call, result ->
            if (call.method != "refresh") {
                result.notImplemented()
            } else {
                try {
                    ScheduleWidgetProvider.refresh(this)
                    result.success(null)
                } catch (error: Exception) {
                    result.error("schedule_widget", error.message, null)
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "accord/piano")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "prepare" -> preparePiano(call.argument<Int>("centerMidi") ?: 60, result)
                    "play" -> {
                        val midi = call.argument<Int>("midi")
                        val pointer = call.argument<Int>("pointer")
                        val volume = call.argument<Double>("volume")?.toFloat() ?: 1f
                        if (pointer != null) waitingTouches.remove(pointer)
                        val sample = midi?.let(pianoSamples::get)
                        if (sample != null) {
                            playSample(sample, volume)
                        } else if (midi != null && pointer != null) {
                            val queued = pianoQueue.remove(midi)
                            if (queued) pianoQueue.addFirst(midi)
                            if (queued || midi in pianoDecoding.values) waitingTouches[pointer] = midi to volume
                        }
                        result.success(null)
                    }
                    "releasePointer" -> {
                        call.argument<Int>("pointer")?.let { waitingTouches.remove(it) }
                        result.success(null)
                    }
                    "close" -> {
                        closePiano()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun configureReminders(engine: FlutterEngine) {
        reminderChannel = MethodChannel(engine.dartExecutor.binaryMessenger, "accord/concert_reminders")
        reminderChannel?.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "replace" -> {
                        ConcertAlarms.replace(this, call.arguments as String)
                        result.success(null)
                    }
                    "canScheduleExactly" -> result.success(ConcertAlarms.canScheduleExactly(this))
                    "requestPermission" -> {
                        if (ConcertAlarms.notificationsAllowed(this)) {
                            result.success(true)
                        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED &&
                            permissionResult == null
                        ) {
                            permissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), notificationRequest)
                        } else result.success(false)
                    }
                    "openExactSettings" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            startActivity(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))
                        }
                        result.success(null)
                    }
                    "initialConcert" -> {
                        concertListenerEngine = WeakReference(engine)
                        listeningForConcerts = true
                        result.success(takeScheduleEvent(intent))
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                if (permissionResult === result) permissionResult = null
                result.error("concert_reminders", error.message, null)
            }
        }
        // The music service may keep Dart alive while Android recreates the activity.
        listeningForConcerts = concertListenerEngine?.get() === engine
        if (listeningForConcerts) deliverScheduleIntent(intent)
    }

    private fun takeScheduleEvent(source: Intent): String? {
        if (source.action != ConcertAlarms.openAction &&
            source.action != ScheduleWidgetProvider.openAction) return null
        val event = source.getStringExtra(ConcertAlarms.eventExtra)
        source.removeExtra(ConcertAlarms.eventExtra)
        return event
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (listeningForConcerts) {
            deliverScheduleIntent(intent)
        }
    }

    private fun deliverScheduleIntent(intent: Intent) {
        takeScheduleEvent(intent)?.let { reminderChannel?.invokeMethod("openConcert", it) }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == notificationRequest) {
            permissionResult?.success(ConcertAlarms.notificationsAllowed(this))
            permissionResult = null
        }
    }

    private fun playSample(sample: Int, volume: Float) {
        val pool = pianoPool ?: return
        if (pianoStreams.size == pianoStreamLimit) pool.stop(pianoStreams.removeFirst())
        val stream = pool.play(sample, volume, volume, 1, 0, 1f)
        if (stream != 0) pianoStreams.addLast(stream)
    }

    private fun preparePiano(centerMidi: Int, result: MethodChannel.Result) {
        pianoHandler.removeCallbacks(releaseIdlePiano)
        if (pianoPool != null && pianoLoad == null) {
            result.success(null)
            return
        }
        releasePiano()
        pianoLoad = result
        try {
            val pool = SoundPool.Builder()
                .setMaxStreams(pianoStreamLimit)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_GAME)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .build()
            pianoPool = pool
            val ordered = (21..108).sortedBy { kotlin.math.abs(it - centerMidi.coerceIn(21, 108)) }
            pianoQueue.addAll(ordered)
            pianoFirstKeys.addAll(ordered.take(16))
            pool.setOnLoadCompleteListener { source, sample, status ->
                if (pianoPool !== source) return@setOnLoadCompleteListener
                val midi = pianoDecoding.remove(sample) ?: return@setOnLoadCompleteListener
                val touches = waitingTouches.filterValues { it.first == midi }
                touches.keys.forEach { waitingTouches.remove(it) }
                if (status == 0) {
                    pianoSamples[midi] = sample
                    touches.values.forEach { (_, volume) -> playSample(sample, volume) }
                } else {
                    Log.w("AccordPiano", "Could not decode MIDI $midi: $status")
                }
                pianoFirstKeys.remove(midi)
                loadNextPianoSamples(pool)
            }
            loadNextPianoSamples(pool)
        } catch (error: Exception) {
            failPiano(error.message ?: "Не удалось подготовить пианино")
        }
    }

    private fun loadNextPianoSamples(pool: SoundPool) {
        while (pianoDecoding.size < 4 && pianoQueue.isNotEmpty()) {
            val midi = pianoQueue.removeFirst()
            try {
                val loader = FlutterInjector.instance().flutterLoader()
                val key = loader.getLookupKeyForAsset("assets/sounds/midi_$midi.mp3")
                val sample = assets.openFd(key).use { pool.load(it, 1) }
                check(sample != 0)
                pianoDecoding[sample] = midi
            } catch (error: Exception) {
                pianoFirstKeys.remove(midi)
                waitingTouches.entries.removeAll { it.value.first == midi }
                Log.w("AccordPiano", "Could not load MIDI $midi", error)
            }
        }
        val readiness = pianoLoad ?: return
        if (pianoFirstKeys.isEmpty() && pianoSamples.isNotEmpty()) {
            pianoLoad = null
            readiness.success(null)
        } else if (pianoQueue.isEmpty() && pianoDecoding.isEmpty() && pianoSamples.isEmpty()) {
            failPiano("Не удалось подготовить звуки пианино")
        }
    }

    private fun failPiano(message: String) {
        pianoLoad?.error("piano_load", message, null)
        pianoLoad = null
        releasePiano()
    }

    private fun releasePiano() {
        pianoHandler.removeCallbacks(releaseIdlePiano)
        pianoLoad?.error("piano_cancelled", "Загрузка пианино отменена", null)
        pianoLoad = null
        pianoPool?.release()
        pianoPool = null
        pianoSamples.clear()
        pianoStreams.clear()
        pianoQueue.clear()
        pianoDecoding.clear()
        pianoFirstKeys.clear()
        waitingTouches.clear()
    }

    private fun closePiano() {
        if (pianoLoad != null) {
            releasePiano()
            return
        }
        val pool = pianoPool ?: return
        waitingTouches.clear()
        pianoStreams.forEach { pool.stop(it) }
        pianoStreams.clear()
        pianoHandler.removeCallbacks(releaseIdlePiano)
        pianoHandler.postDelayed(releaseIdlePiano, 45_000L)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        pdfPages?.dispose()
        pdfPages = null
        reminderChannel?.setMethodCallHandler(null)
        reminderChannel = null
        scheduleWidgetChannel?.setMethodCallHandler(null)
        scheduleWidgetChannel = null
        listeningForConcerts = false
        permissionResult?.success(false)
        permissionResult = null
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "accord/piano")
            .setMethodCallHandler(null)
        releasePiano()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
