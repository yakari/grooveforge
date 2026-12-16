package com.grooveforge.grooveforge

import android.content.Context
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.content.Intent
import android.view.KeyEvent
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.NonNull
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val TAG = "GrooveForge"
    private val CHANNEL = "com.grooveforge.grooveforge/audio_config"
    private val mainHandler = Handler(Looper.getMainLooper())
    private var methodChannel: MethodChannel? = null
    private var audioManager: AudioManager? = null

    /** Answers the document picker for project files; see [onActivityResult]. */
    private var projectDocuments: ProjectDocumentPlugin? = null

    /**
     * Hands the project picker's answer to [ProjectDocumentPlugin]; any other
     * request goes on to Flutter's plugins (file_picker and the like).
     */
    @Deprecated("Activity result API kept for the plugins that still use it")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (projectDocuments?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    // ── Audio focus ──────────────────────────────────────────────────────────
    //
    // Android has no way for an app to lock other apps out of the audio
    // hardware — AAudio's EXCLUSIVE (MMAP) mode is exclusive over a device
    // *endpoint*, not over the system, and the only thing it does when
    // another app already holds it is make GrooveForge fall back to a shared
    // stream. Audio focus is the mechanism that actually makes the other app
    // stop, and without requesting it GrooveForge was simply one more player
    // in the mix.
    //
    // Two symptoms this addresses. Plugging a jack makes Spotify start
    // playing, because nothing told it not to. And a media app that was
    // already running holds the low-latency path, which forces GrooveForge
    // onto a contended shared stream — heard as audio cutting every few
    // hundred milliseconds.
    //
    // AUDIOFOCUS_GAIN, not one of the TRANSIENT variants: a musical
    // instrument is not a notification that borrows the output for a second
    // and hands it back. Other media apps are expected to stop, not duck.
    private var audioFocusRequest: AudioFocusRequest? = null

    /// Whether to take audio focus at all.
    ///
    /// On. It was parked while the output path was broken — it had landed in
    /// the same build as an over-eager stream-recovery loop, and with no
    /// headphone output there was no way to tell which change caused what.
    /// The stream is stable now, and focus turns out to be load-bearing for
    /// more than silencing other players: MediaSessionService decides who
    /// receives the transport keys largely by who holds audio focus, so
    /// without it the media session claimed below is passed over and the keys
    /// go to whichever media app has focus instead.
    private val takeAudioFocus = true

    private val focusListener = AudioManager.OnAudioFocusChangeListener { change ->
        // Deliberately no reaction beyond logging. Pausing the engine on
        // focus loss would kill a live performance the moment a notification
        // arrived, and GrooveForge is an instrument: the player decides when
        // it stops.
        Log.i(TAG, "Audio focus changed: $change")
    }

    /// Asks the system to hand this app the output and stop other players.
    private fun requestAudioFocus() {
        if (!takeAudioFocus) return
        val am = audioManager ?: return
        if (audioFocusRequest != null) return

        val attributes = AudioAttributes.Builder()
            // Matches the AAudio stream's own usage, so the platform routes
            // and prioritises both halves of the app the same way.
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()

        val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
            .setAudioAttributes(attributes)
            // Never let the system quietly duck the instrument under a
            // notification; a harmony dropping 20 dB mid-phrase is worse than
            // the notification being inaudible.
            .setWillPauseWhenDucked(false)
            .setOnAudioFocusChangeListener(focusListener, mainHandler)
            .build()

        val result = am.requestAudioFocus(request)
        if (result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            audioFocusRequest = request
            Log.i(TAG, "Audio focus granted — other media apps asked to stop")
        } else {
            Log.w(TAG, "Audio focus request refused ($result); another app keeps the output")
        }
    }

    /// Hands focus back, so whatever was playing may resume.
    private fun abandonAudioFocus() {
        val am = audioManager ?: return
        audioFocusRequest?.let {
            am.abandonAudioFocusRequest(it)
            audioFocusRequest = null
            Log.i(TAG, "Audio focus released")
        }
    }

    // ── Media buttons ────────────────────────────────────────────────────────
    //
    // GrooveForge has to own the transport keys while it is on screen, and the
    // reason is not convenience.
    //
    // A media key that reaches the system with no app holding a media session
    // does not get dropped: Android broadcasts ACTION_MEDIA_BUTTON, several
    // installed apps claim it, and the user is shown a "Complete action
    // using..." chooser — after which the key is handed to whichever media app
    // answers, which then starts playing over the top of the performance.
    //
    // That is not hypothetical here. A USB-C audio dongle sends a
    // KEYCODE_MEDIA_PLAY_PAUSE and can be re-enumerated by the platform before
    // it sends the matching key-up; the input system then auto-repeats a key
    // that will never be released, around twenty times a second, indefinitely.
    // One piece of flaky hardware becomes a chooser dialog on top of the
    // instrument and someone else's music in the monitors.
    //
    // Owning the keys makes a stuck key harmless: it is delivered here and
    // discarded. Two layers, because media keys can arrive by two routes —
    // dispatchKeyEvent for the focused window, and the media session for keys
    // the system routes through MediaSessionService.
    private var mediaSession: MediaSession? = null

    /// Whether [keyCode] is a transport key GrooveForge should swallow.
    ///
    /// Volume keys are deliberately absent: the player still needs those, and
    /// they do not trigger the chooser.
    private fun isTransportKey(keyCode: Int): Boolean = when (keyCode) {
        KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
        KeyEvent.KEYCODE_MEDIA_PLAY,
        KeyEvent.KEYCODE_MEDIA_PAUSE,
        KeyEvent.KEYCODE_MEDIA_STOP,
        KeyEvent.KEYCODE_MEDIA_NEXT,
        KeyEvent.KEYCODE_MEDIA_PREVIOUS,
        KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
        KeyEvent.KEYCODE_MEDIA_REWIND,
        KeyEvent.KEYCODE_HEADSETHOOK -> true
        else -> false
    }

    /// Swallows transport keys before anything else can act on them.
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (isTransportKey(event.keyCode)) return true
        return super.dispatchKeyEvent(event)
    }

    /// Claims the media session, so transport keys routed through
    /// MediaSessionService land here rather than in the system's fallback.
    ///
    /// The session reports itself as playing: a paused or stopped session is
    /// not the one the platform picks when deciding who owns the buttons, and
    /// being passed over is the whole failure being fixed.
    private fun startMediaSession() {
        if (mediaSession != null) return

        val session = MediaSession(this, "GrooveForge")
        session.setCallback(object : MediaSession.Callback() {
            // Accept and discard. Returning true stops the event being
            // passed on to the broadcast fallback.
            override fun onMediaButtonEvent(mediaButtonIntent: Intent): Boolean {
                Log.i(TAG, "Transport key swallowed: $mediaButtonIntent")
                return true
            }

            // The transport means nothing to an instrument — there is no
            // track to start or stop — so these exist only to keep the
            // platform from looking for someone who does implement them.
            override fun onPlay() {}
            override fun onPause() {}
            override fun onStop() {}
        })

        session.setPlaybackState(
            PlaybackState.Builder()
                .setActions(
                    PlaybackState.ACTION_PLAY_PAUSE or
                        PlaybackState.ACTION_PLAY or
                        PlaybackState.ACTION_PAUSE
                )
                .setState(
                    PlaybackState.STATE_PLAYING,
                    PlaybackState.PLAYBACK_POSITION_UNKNOWN,
                    1.0f
                )
                .build()
        )
        session.isActive = true
        mediaSession = session
        Log.i(TAG, "Media session active — transport keys belong to GrooveForge")
    }

    /// Releases the session, handing the keys back to whatever plays next.
    private fun stopMediaSession() {
        mediaSession?.let {
            it.isActive = false
            it.release()
            Log.i(TAG, "Media session released")
        }
        mediaSession = null
    }

    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<AudioDeviceInfo>) {
            mainHandler.post { methodChannel?.invokeMethod("audioDevicesChanged", null) }
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<AudioDeviceInfo>) {
            mainHandler.post { methodChannel?.invokeMethod("audioDevicesChanged", null) }
        }
    }

    /**
     * Registers the Google Play tips plugin when this build contains it.
     *
     * PlayTipsPlugin lives under src/play, which only the Play Store bundle
     * compiles (`-P play=true`, see play.gradle): the billing library is not
     * free software, so F-Droid deletes that folder before building. Looking
     * the class up by name lets this file compile in every build; in F-Droid's
     * and the GitHub APK the class is missing and Dart sees no tips.
     */
    private fun registerPlayTips(engine: FlutterEngine) {
        val plugin = try {
            Class.forName("com.grooveforge.grooveforge.play.PlayTipsPlugin")
        } catch (e: ClassNotFoundException) {
            return
        }
        plugin.getMethod("register", FlutterEngine::class.java, android.app.Activity::class.java)
            .invoke(null, engine, this)
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        // ── Theremin camera distance plugin ───────────────────────────────────
        // Streams front-camera focal distance as normalized [0, 1] values for
        // the camera-mode Theremin. MethodChannel handles start/stop; the main
        // EventChannel carries the per-frame distance stream; the preview
        // EventChannel carries 5 fps JPEG thumbnails for the pad background.
        // Which output the sound is going to, so overdub compensation can be
        // stored per route rather than as one number for every headset.
        val audioRoutePlugin = AudioRoutePlugin(this)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AudioRoutePlugin.METHOD_CHANNEL
        ).setMethodCallHandler(audioRoutePlugin)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AudioRoutePlugin.EVENT_CHANNEL
        ).setStreamHandler(audioRoutePlugin)

        val thereminCameraPlugin = ThereminCameraPlugin(this)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ThereminCameraPlugin.METHOD_CHANNEL
        ).setMethodCallHandler(thereminCameraPlugin)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ThereminCameraPlugin.EVENT_CHANNEL
        ).setStreamHandler(thereminCameraPlugin)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ThereminCameraPlugin.PREVIEW_CHANNEL
        ).setStreamHandler(thereminCameraPlugin.previewStreamHandler())

        // ── Media decoding for formats the bundled decoders cannot read ──────
        // AAC/M4A and the audio track of a video container, via the platform's
        // own MediaExtractor and MediaCodec — system APIs, so nothing is
        // bundled and F-Droid has nothing to object to.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            MediaDecoderPlugin.METHOD_CHANNEL
        ).setMethodCallHandler(MediaDecoderPlugin())

        // ── Project files through the document picker ─────────────────────
        // Saves keep the ".gf" extension and the app keeps access to the
        // file, so a project can be saved again in place.
        val projectDocumentPlugin = ProjectDocumentPlugin(this)
        projectDocuments = projectDocumentPlugin
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ProjectDocumentPlugin.METHOD_CHANNEL
        ).setMethodCallHandler(projectDocumentPlugin)

        // ── Optional tips through Google Play Billing (Play build only) ─────
        registerPlayTips(flutterEngine)

        channel.setMethodCallHandler { call, result ->
            val am = audioManager!!
            when (call.method) {
                "getAudioInputDevices" -> {
                    val allDevices = am.getDevices(AudioManager.GET_DEVICES_ALL)
                    // Use type allowlist + isSource to exclude the sink side of bidirectional
                    // USB headsets (e.g. CS202 shows as two separate AudioDeviceInfo objects)
                    val inputTypes = setOf(
                        AudioDeviceInfo.TYPE_BUILTIN_MIC,
                        AudioDeviceInfo.TYPE_WIRED_HEADSET,
                        AudioDeviceInfo.TYPE_USB_DEVICE,
                        AudioDeviceInfo.TYPE_USB_HEADSET,
                        AudioDeviceInfo.TYPE_USB_ACCESSORY,
                        AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
                        AudioDeviceInfo.TYPE_LINE_ANALOG,
                        AudioDeviceInfo.TYPE_LINE_DIGITAL,
                        AudioDeviceInfo.TYPE_AUX_LINE,
                        AudioDeviceInfo.TYPE_TELEPHONY,
                    )
                    val inputDevices = allDevices.filter { it.type in inputTypes && it.isSource }
                    result.success(enumerateDevices(inputDevices.toTypedArray(), "Input"))
                }
                "getAudioOutputDevices" -> {
                    // GET_DEVICES_OUTPUTS misses wired headsets when a USB audio device (mic)
                    // is active on the same hub. Query all devices and filter to sinks instead.
                    val allDevices = am.getDevices(AudioManager.GET_DEVICES_ALL)
                    val outputDevices = allDevices.filter { it.isSink }
                    result.success(enumerateDevices(outputDevices.toTypedArray(), "Output"))
                }
                "getAudioDeviceDetails" -> {
                    // Returns full AudioDeviceInfo data for every device on the
                    // system — used by the USB audio debug screen to investigate
                    // multi-device routing support.
                    val allDevices = am.getDevices(AudioManager.GET_DEVICES_ALL)
                    result.success(allDevices.map { device ->
                        val typeString = deviceTypeString(device.type)
                        val map = mutableMapOf<String, Any>(
                            "id" to device.id,
                            "productName" to device.productName.toString(),
                            "type" to device.type,
                            "typeString" to typeString,
                            "isSource" to device.isSource,
                            "isSink" to device.isSink,
                            "sampleRates" to device.sampleRates.toList(),
                            "channelCounts" to device.channelCounts.toList(),
                            "channelMasks" to device.channelMasks.toList(),
                            "encodings" to device.encodings.toList(),
                        )
                        // API 28+ fields
                        if (android.os.Build.VERSION.SDK_INT >= 28) {
                            map["address"] = device.address
                        }
                        map
                    })
                }
                "setSystemVolume" -> {
                    // Set the system media volume to a percentage (0-100).
                    // Maps CC 0-127 → 0-100% → 0-maxVolume on STREAM_MUSIC.
                    val pct = call.argument<Int>("percent") ?: 50
                    val maxVol = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
                    val vol = (pct * maxVol / 100).coerceIn(0, maxVol)
                    am.setStreamVolume(AudioManager.STREAM_MUSIC, vol, 0)
                    result.success(null)
                }
                "getAndroidSdkVersion" -> {
                    result.success(android.os.Build.VERSION.SDK_INT)
                }
                "isHandset" -> {
                    result.success(isHandset())
                }
                "startBluetoothSco" -> {
                    am.startBluetoothSco()
                    am.isBluetoothScoOn = true
                    result.success(null)
                }
                "stopBluetoothSco" -> {
                    am.stopBluetoothSco()
                    am.isBluetoothScoOn = false
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onResume() {
        super.onResume()
        audioManager?.registerAudioDeviceCallback(deviceCallback, mainHandler)
        startMediaSession()
        requestAudioFocus()
    }

    override fun onPause() {
        super.onPause()
        audioManager?.unregisterAudioDeviceCallback(deviceCallback)
        // Both the session and the focus go on pause rather than on destroy:
        // holding either while backgrounded would keep every other app
        // silenced, and would swallow the transport keys of whatever the user
        // switched to.
        stopMediaSession()
        abandonAudioFocus()
    }

    /// Human-readable label for an [AudioDeviceInfo.type] constant.
    private fun deviceTypeString(type: Int): String = when (type) {
        AudioDeviceInfo.TYPE_BUILTIN_MIC -> "Built-in Mic"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "Built-in Speaker"
        AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> "Built-in Earpiece"
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "Bluetooth SCO"
        AudioDeviceInfo.TYPE_BLUETOOTH_A2DP -> "Bluetooth A2DP"
        AudioDeviceInfo.TYPE_USB_DEVICE -> "USB Device"
        AudioDeviceInfo.TYPE_USB_HEADSET -> "USB Headset"
        AudioDeviceInfo.TYPE_USB_ACCESSORY -> "USB Accessory"
        AudioDeviceInfo.TYPE_WIRED_HEADSET -> "Wired Headset"
        AudioDeviceInfo.TYPE_WIRED_HEADPHONES -> "Wired Headphones"
        AudioDeviceInfo.TYPE_TELEPHONY -> "Telephony"
        AudioDeviceInfo.TYPE_BUS -> "Bus"
        AudioDeviceInfo.TYPE_LINE_ANALOG -> "Line Analog"
        AudioDeviceInfo.TYPE_LINE_DIGITAL -> "Line Digital"
        AudioDeviceInfo.TYPE_AUX_LINE -> "Aux Line"
        AudioDeviceInfo.TYPE_HEARING_AID -> "Hearing Aid"
        AudioDeviceInfo.TYPE_HDMI -> "HDMI"
        AudioDeviceInfo.TYPE_HDMI_ARC -> "HDMI ARC"
        AudioDeviceInfo.TYPE_DOCK -> "Dock"
        else -> "Type $type"
    }

    private fun enumerateDevices(devices: Array<AudioDeviceInfo>, direction: String): List<Map<String, Any>> {
        return devices.map { device ->
            val typeString = deviceTypeString(device.type)
            val displayName = "${device.productName} ($typeString)"

            mapOf(
                "id" to device.id,
                "name" to displayName,
                "type" to device.type,
                "isBluetooth" to (device.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || device.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP)
            )
        }
    }

    /**
     * Whether this device is held in the hand like a phone, for the display
     * defaults: a phone, or a foldable even when unfolded (its inner screen
     * is tablet-sized, but it is still a phone). A foldable is told by its
     * hinge angle sensor (API 30+); anything else by its smallest screen
     * width, under 600 dp for a phone, as Android's own layouts do.
     */
    private fun isHandset(): Boolean {
        val foldable = android.os.Build.VERSION.SDK_INT >= 30 &&
            packageManager.hasSystemFeature(
                android.content.pm.PackageManager.FEATURE_SENSOR_HINGE_ANGLE
            )
        return foldable || resources.configuration.smallestScreenWidthDp < 600
    }
}
