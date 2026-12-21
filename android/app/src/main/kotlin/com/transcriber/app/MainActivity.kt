package com.transcriber.app

import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var textDocuments: TextDocumentChannel? = null
    private var updateChannel: UpdateChannel? = null
    private var startupAllowed = false
    private var launcherIconChannel: LauncherIconChannel? = null
    private var resetChannel: AppResetChannel? = null
    private var recordingChannel: BoundedRecordingChannel? = null
    private var sensitiveClipboardChannel: SensitiveClipboardChannel? = null
    private var audioDocumentPickerChannel: AudioDocumentPickerChannel? = null
    private var audioCacheChannel: AudioCacheChannel? = null
    private val audioDocumentPicker by lazy {
        AudioDocumentPicker(::launchAudioDocumentPicker, ::startAudioImport) {
            BoundedAudioImports.canRead(this, it)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        audioDocumentPicker.restore(savedInstanceState?.getInt(audioPickerRequestKey) ?: 0)
        val incoming = intent
        val shareIntent = incoming.takeIf(::isExternalMediaIntent)?.let {
            Intent(it).setClass(this, ShareActivity::class.java)
        }
        startupAllowed = shareIntent == null && incoming.action == Intent.ACTION_MAIN
        if (shareIntent != null) {
            // Only ShareActivity should receive the media intent.
            setIntent(Intent())
        }
        super.onCreate(savedInstanceState)
        // A restored main task must not recreate a fresh share and upload again.
        if (shareIntent != null && savedInstanceState == null) startActivity(shareIntent)
    }

    override fun onNewIntent(intent: Intent) {
        if (isExternalMediaIntent(intent)) {
            setIntent(Intent())
            startActivity(Intent(intent).setClass(this, ShareActivity::class.java))
            return
        }
        super.onNewIntent(intent)
    }

    private fun isExternalMediaIntent(intent: Intent): Boolean =
        intent.action in setOf(Intent.ACTION_VIEW, Intent.ACTION_SEND, Intent.ACTION_SEND_MULTIPLE)

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putInt(audioPickerRequestKey, audioDocumentPicker.savedRequestCode())
    }

    @Suppress("DEPRECATION") // FlutterActivity uses the platform result callback, not ComponentActivity.
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (updateChannel?.handleSave(requestCode, resultCode, data) == true) return
        if (textDocuments?.handle(requestCode, resultCode, data) == true) return
        if (!audioDocumentPicker.onActivityResult(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    @Suppress("DEPRECATION")
    private fun launchAudioDocumentPicker(intent: Intent, requestCode: Int) {
        startActivityForResult(intent, requestCode)
    }

    private fun startAudioImport(uri: Uri, mimeType: String?): ShareImportCoordinator {
        val control = BoundedAudioImports.createControl()
        val context = applicationContext
        val owner = audioCacheChannel?.owner
        return BoundedAudioImports.createCoordinator(control).also { coordinator ->
            coordinator.start {
                owner?.let {
                    ShareAudioCache(context.cacheDir, context.contentResolver, it) {
                        /* The channel reports failure. */
                    }.copy(uri, mimeType, control)
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        updateChannel = UpdateChannel(this, messenger, startupAllowed)
        launcherIconChannel = LauncherIconChannel(applicationContext, messenger)
        resetChannel = AppResetChannel(applicationContext, messenger)
        textDocuments = TextDocumentChannel(this, messenger)
        KeyboardSettingsChannel(this, messenger).register()
        val owner = AudioCacheQuota.shared.owner(cacheDir)
        audioCacheChannel = AudioCacheChannel(messenger, owner).also { it.register() }
        recordingChannel = BoundedRecordingChannel(this, messenger, owner).also { it.register() }
        sensitiveClipboardChannel = SensitiveClipboardChannel(this, messenger).also { it.register() }
        audioDocumentPickerChannel = AudioDocumentPickerChannel(messenger, audioDocumentPicker).also { it.register() }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        textDocuments?.dispose()
        textDocuments = null
        updateChannel?.dispose()
        updateChannel = null
        launcherIconChannel?.dispose()
        resetChannel?.dispose()
        resetChannel = null
        launcherIconChannel = null
        audioDocumentPickerChannel?.dispose()
        audioDocumentPickerChannel = null
        sensitiveClipboardChannel?.dispose()
        sensitiveClipboardChannel = null
        recordingChannel?.dispose()
        recordingChannel = null
        audioCacheChannel?.dispose()
        audioCacheChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private companion object {
        const val audioPickerRequestKey = "audio_document_picker_request"
    }
}
