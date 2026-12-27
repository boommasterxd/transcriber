package com.transcriber.app

import android.Manifest
import android.app.UiAutomation
import android.content.ComponentName
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.text.InputType
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InputConnection
import android.view.inspector.WindowInspector
import android.widget.EditText
import androidx.annotation.RequiresApi
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.filters.SdkSuppress
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ExecutionException
import java.util.concurrent.TimeUnit
import java.util.concurrent.TimeoutException

@RunWith(AndroidJUnit4::class)
class InputMethodDeviceTest {
    @Test
    fun externalEditorReceivesDictationTextAndHonorsInputRestrictions() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val target = instrumentation.targetContext
        val fixture = instrumentation.context
        val component = ComponentName(target, TranscriberInputMethodService::class.java)

        @Suppress("DEPRECATION")
        val service = target.packageManager.getServiceInfo(component, PackageManager.GET_META_DATA)
        assertTrue(service.exported)
        assertEquals(Manifest.permission.BIND_INPUT_METHOD, service.permission)
        assertEquals(R.xml.input_method, service.metaData.getInt("android.view.im"))
        assertEquals(
            "Device test requires an isolated app with the microphone permission denied",
            PackageManager.PERMISSION_DENIED,
            target.checkSelfPermission(Manifest.permission.RECORD_AUDIO),
        )
        assertEquals(target.applicationInfo.uid, Process.myUid())
        assertNotEquals(Process.myUid(), fixture.applicationInfo.uid)
        val transcriber = component.flattenToShortString()
        DeviceUi(instrumentation).use { ui ->
            val previous = ui.shell("settings get secure default_input_method")
            assertTrue(
                "Device test requires a previous system keyboard",
                previous.contains('/') && previous != transcriber,
            )
            val alreadyEnabled = ui.shell("ime list -s").lineSequence().any { it == transcriber }
            try {
                ui.shell("ime enable $transcriber")
                ui.shell("ime set $transcriber")
                assertEquals(transcriber, ui.shell("settings get secure default_input_method"))
                ui.launchFixture()
                ui.tap(ExternalDeviceFixtureActivity.EDITOR_PREFIX)
                verifyKeyboardRecreation(ui, fixture.packageName)
                verifyTextDelivery(ui, fixture.packageName)
                ui.tap(ExternalDeviceFixtureActivity.PROTECTED_EDITOR_HINT)
                ui.requireLabel(
                    "You can’t dictate in this protected field.",
                    "In diesem geschützten Feld kannst du nicht diktieren.",
                )
            } finally {
                ui.shell("ime set $previous")
                if (!alreadyEnabled) ui.shell("ime disable $transcriber")
            }
        }
    }

    private fun verifyKeyboardRecreation(ui: DeviceUi, fixturePackage: String) {
        ui.requireLabel("Start dictation", "Diktat starten")
        // Exercise Android's real input-frame reset without changing the device's settings.
        awaitOnMain("Transcriber did not attach to the external fixture editor") {
            val ime = findFixtureIme(fixturePackage) ?: return@awaitOnMain null
            val changed = Configuration(ime.resources.configuration)
            changed.orientation = if (changed.orientation == Configuration.ORIENTATION_PORTRAIT) {
                Configuration.ORIENTATION_LANDSCAPE
            } else {
                Configuration.ORIENTATION_PORTRAIT
            }
            ime.onConfigurationChanged(changed)
        }
        // Android can expose the button before the IME has finished sliding into place.
        ui.requireLabel("Start dictation", "Diktat starten")
        ui.waitForIdle(imeIdleMillis, imeSetupTimeoutMillis)
        ui.tap("Start dictation", "Diktat starten")
        ui.requireLabel(
            "Allow microphone access in app settings.",
            "Erlaube den Mikrofonzugriff in den App-Einstellungen.",
        )
    }

    @Test
    @SdkSuppress(minSdkVersion = Build.VERSION_CODES.TIRAMISU)
    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    fun floatingDictationStopsAtThePasswordEditor() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val target = instrumentation.targetContext
        val fixture = instrumentation.context
        assertNotEquals(Process.myUid(), fixture.applicationInfo.uid)

        val component = ComponentName(target, DictationPillService::class.java)
        val transcriberKeyboard = ComponentName(target, TranscriberInputMethodService::class.java)
        DeviceUi(instrumentation, UiAutomation.FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES).use { ui ->
            val keyboard = ComponentName.unflattenFromString(ui.secureSetting(Settings.Secure.DEFAULT_INPUT_METHOD))
            assertTrue("Select another default keyboard", keyboard != null && keyboard != transcriberKeyboard)
            ui.withPillService(component) {
                ui.launchFixture()
                verifyPillEditorChange(ui, fixture.packageName)
            }
        }
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun verifyPillEditorChange(ui: DeviceUi, fixturePackage: String) {
        val prefix = ExternalDeviceFixtureActivity.EDITOR_PREFIX
        val transcript = " pill dictation"
        val committed = prefix + transcript
        ui.tap(prefix)
        ui.requireEditorText(fixturePackage, prefix)
        val (service, activeSession) = awaitOnMain("The floating pill did not attach above the fixture keyboard") {
            val service = pillWindow()?.context as? DictationPillService ?: return@awaitOnMain null
            val method = service.inputMethod ?: return@awaitOnMain null
            if (method.currentInputEditorInfo?.packageName != fixturePackage) return@awaitOnMain null
            val editor = service.editor
            val session = editor.sessionId
            assertTrue("The floating pill did not accept the ordinary editor", editor.accepts(session))
            checkNotNull(method.currentInputConnection).setSelection(prefix.length, prefix.length)
            assertTrue(editor.write(transcript, composing = false))
            service to session
        }
        ui.requireEditorText(fixturePackage, committed)

        val second = " second"
        awaitOnMain("Could not start a second pill dictation") {
            assertTrue(service.editor.write(second, composing = false))
        }
        ui.requireEditorText(fixturePackage, committed + second)
        val middle = " inserted"
        awaitOnMain("Could not insert a pill dictation between existing words") {
            checkNotNull(service.inputMethod?.currentInputConnection).setSelection(prefix.length, prefix.length)
            assertTrue(service.editor.write(middle, composing = false))
        }
        val preserved = prefix + middle + transcript + second
        ui.requireEditorText(fixturePackage, preserved)
        awaitOnMain("Could not select the middle of the pill fixture") {
            checkNotNull(service.inputMethod?.currentInputConnection)
                .setSelection(prefix.length, prefix.length + middle.length)
        }
        val replaced = verifyReplacement(ui, fixturePackage, service.editor, preserved)
        val passwordHint = ExternalDeviceFixtureActivity.PROTECTED_EDITOR_HINT
        ui.tap(passwordHint)
        awaitOnMain("The accessibility input method did not receive the fixture password field") {
            val info = service.inputMethod?.currentInputEditorInfo ?: return@awaitOnMain null
            val variation = info.inputType and InputType.TYPE_MASK_VARIATION
            if (info.packageName != fixturePackage || variation != InputType.TYPE_TEXT_VARIATION_PASSWORD) {
                return@awaitOnMain null
            }
            assertNull("The floating pill remained attached over a password field", pillWindow())
            val editor = service.editor
            assertNotEquals(activeSession, editor.sessionId)
            assertFalse("The previous dictation session still accepts results", editor.accepts(activeSession))
            assertFalse(
                "A late result could write to the password field",
                editor.write(" late dictation", composing = false),
            )
        }
        ui.waitForIdle(imeIdleMillis, imeSetupTimeoutMillis)
        val password = ui.requireLabel(passwordHint)
        assertEquals(fixturePackage, password.packageName?.toString())
        assertTrue("The password field must have focus", password.isFocused && password.isPassword)
        assertTrue("The password field must stay empty", password.isShowingHintText)
        ui.requireLabel(replaced)
    }

    private fun pillWindow(): PillDragLayout? =
        WindowInspector.getGlobalWindowViews().filterIsInstance<PillDragLayout>().firstOrNull()

    private fun DeviceUi.withPillService(component: ComponentName, verify: () -> Unit) {
        val key = Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        val previous = secureSetting(key)
        val services = previous.takeUnless { it == "null" }.orEmpty()
        if (services.split(':').any { ComponentName.unflattenFromString(it) == component }) {
            verify()
            return
        }
        val enabled = listOf(services, component.flattenToShortString()).filter(String::isNotEmpty).joinToString(":")
        try {
            setEnabledAccessibilityServices(enabled)
            verify()
        } finally {
            setEnabledAccessibilityServices(previous)
        }
    }

    private fun DeviceUi.secureSetting(key: String): String = shell("settings --user current get secure $key")

    private fun DeviceUi.setEnabledAccessibilityServices(services: String) {
        val key = Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        if (services == "null") {
            shell("settings --user current delete secure $key")
        } else {
            // UiAutomation executes an argument vector without a shell.
            require(services.all { it.isLetterOrDigit() || it in "_.$:/-" })
            shell("settings --user current put secure $key $services")
        }
        assertTrue("Could not set the enabled accessibility services", secureSetting(key) == services)
    }

    private fun verifyTextDelivery(ui: DeviceUi, fixturePackage: String) {
        val prefix = ExternalDeviceFixtureActivity.EDITOR_PREFIX
        val draft = " initial draft"
        val transcript = " committed dictation"
        val discarded = " discarded draft"
        val committed = prefix + transcript
        ui.requireEditorText(fixturePackage, prefix)
        val ime = awaitOnMain("Transcriber did not attach to the external fixture editor") {
            findFixtureIme(fixturePackage)
        }
        val (editor, sessionId) = awaitOnMain("Could not read the active editor session") {
            ime.editorContext().let { it to it.sessionId }
        }
        fun activeConnection(): InputConnection {
            assertEquals(fixturePackage, ime.currentInputEditorInfo?.packageName)
            assertTrue(ime.isInputViewShown && editor.accepts(sessionId))
            return checkNotNull(ime.currentInputConnection)
        }
        awaitOnMain("Could not compose the initial draft") {
            val connection = activeConnection()
            assertTrue(connection.setSelection(prefix.length, prefix.length))
            assertTrue(editor.setComposition(connection, draft))
        }
        ui.requireEditorText(fixturePackage, prefix + draft)
        awaitOnMain("The external editor did not acknowledge the initial draft") {
            val connection = activeConnection()
            if (editor.confirmedCaret != prefix.length + draft.length) return@awaitOnMain null
            assertTrue(connection.setSelection(2, 2))
        }
        awaitOnMain("Could not commit after moving the cursor outside the draft") {
            val connection = activeConnection()
            if (editor.confirmedCaret != 2) return@awaitOnMain null
            assertTrue(editor.commitComposition(connection, transcript))
        }
        ui.requireEditorText(fixturePackage, committed)
        val second = " second"
        awaitOnMain("Could not start another dictation at the caret") {
            assertTrue(editor.write(second, composing = true))
        }
        ui.requireEditorText(fixturePackage, committed + second)
        awaitOnMain("Could not finish the second dictation") {
            assertTrue(editor.write(second, composing = false))
        }
        val middle = " inserted"
        awaitOnMain("Could not insert between previous dictations") {
            assertTrue(activeConnection().setSelection(prefix.length, prefix.length))
            assertTrue(editor.write(middle, composing = false))
        }
        val preserved = prefix + middle + transcript + second
        ui.requireEditorText(fixturePackage, preserved)
        awaitOnMain("Could not compose the discarded draft") {
            assertTrue(editor.write(discarded, composing = true))
        }
        ui.requireEditorText(fixturePackage, prefix + middle + discarded + transcript + second)
        awaitOnMain("The external editor did not acknowledge the composing span") {
            activeConnection()
            if (editor.confirmedCaret == null) return@awaitOnMain null
            assertTrue(editor.clearComposition())
        }
        ui.requireEditorText(fixturePackage, preserved)
        awaitOnMain("Could not select the middle of the keyboard fixture") {
            assertTrue(activeConnection().setSelection(prefix.length + middle.length, prefix.length))
        }
        verifyReplacement(ui, fixturePackage, editor, preserved)
    }

    private fun verifyReplacement(
        ui: DeviceUi,
        fixturePackage: String,
        editor: DictationEditor,
        original: String,
    ): String {
        ui.waitForIdle(imeIdleMillis, imeSetupTimeoutMillis)
        awaitOnMain("Selection not available for dictation") {
            assertTrue(editor.canInsert)
            editor.bindSelection()
            assertTrue(editor.write("provisional", composing = true))
            editor.clearComposition()
        }
        ui.requireEditorText(fixturePackage, original)
        awaitOnMain("Final dictation did not replace the selection once") {
            editor.bindSelection()
            assertTrue(editor.write("revision", composing = true))
            assertTrue(editor.write(" replacement", composing = false))
            assertFalse(editor.write("duplicate", composing = false))
        }
        val replaced = original.replace(" inserted", " replacement")
        ui.requireEditorText(fixturePackage, replaced)
        return replaced
    }

    private fun DeviceUi.requireEditorText(fixturePackage: String, expected: String) {
        val node = requireLabel(expected)
        assertEquals(fixturePackage, node.packageName?.toString())
        assertEquals(EditText::class.java.name, node.className?.toString())
        assertTrue(node.isEditable && node.isFocused)
        assertEquals(expected, node.text?.toString())
    }

    private fun findFixtureIme(fixturePackage: String): TranscriberInputMethodService? {
        check(Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) { "IME device tests require API 29 or later" }
        return WindowInspector.getGlobalWindowViews().firstNotNullOfOrNull { root ->
            root.findImeService()?.takeIf { ime ->
                ime.isInputViewShown && ime.currentInputEditorInfo?.packageName == fixturePackage
            }
        }
    }

    private fun View.findImeService(): TranscriberInputMethodService? =
        (context as? TranscriberInputMethodService) ?: if (this is ViewGroup) {
            (0 until childCount).firstNotNullOfOrNull { index -> getChildAt(index).findImeService() }
        } else {
            null
        }

    // Reuse the live coordinator's editor and Android's real selection acknowledgment.
    private fun TranscriberInputMethodService.editorContext(): ImeEditorContext {
        assertEquals(Process.myUid(), applicationInfo.uid)
        val coordinator = TranscriberInputMethodService::class.java.fixtureField("coordinator").get(this)
        return ImeSessionCoordinator::class.java.fixtureField("editor").get(coordinator) as ImeEditorContext
    }

    private fun Class<*>.fixtureField(name: String) = getDeclaredField(name).apply { isAccessible = true }

    private fun <T : Any> awaitOnMain(description: String, operation: () -> T?): T {
        val main = Handler(Looper.getMainLooper())
        val result = CompletableFuture<T>()
        val probe = object : Runnable {
            override fun run() {
                if (result.isDone) return
                val value = runCatching(operation).getOrElse {
                    result.completeExceptionally(it)
                    return
                }
                if (value == null) {
                    main.postDelayed(this, pollIntervalMillis)
                } else {
                    result.complete(value)
                }
            }
        }
        check(main.post(probe))
        try {
            return result.get(editorTimeoutSeconds, TimeUnit.SECONDS)
        } catch (failure: TimeoutException) {
            throw AssertionError(description, failure)
        } catch (failure: ExecutionException) {
            throw failure.cause ?: failure
        } finally {
            result.cancel(false)
            main.removeCallbacks(probe)
        }
    }

    private companion object {
        const val imeIdleMillis = 300L
        const val imeSetupTimeoutMillis = 5_000L
        const val editorTimeoutSeconds = 10L
        const val pollIntervalMillis = 25L
    }
}
