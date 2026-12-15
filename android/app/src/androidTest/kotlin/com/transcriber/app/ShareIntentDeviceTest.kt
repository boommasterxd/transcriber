package com.transcriber.app

import android.content.Intent
import android.content.pm.PackageManager
import android.os.Process
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

@RunWith(AndroidJUnit4::class)
class ShareIntentDeviceTest {
    @Test
    fun shareFromAnotherAppStartsProcessingAndReturnsOnBack() =
        verifySharedAudio(Intent.ACTION_SEND, "Send fixture audio")

    @Test
    fun openFromAnotherAppStartsProcessingAndReturnsOnBack() =
        verifySharedAudio(Intent.ACTION_VIEW, "Open fixture audio")

    @Test
    fun sharingTwoAudioFilesImportsOnlyTheFirst() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val sharedCache = File(instrumentation.targetContext.cacheDir, "shared")
        val before = sharedCache.listFiles().orEmpty().toSet()
        val action = Intent.ACTION_SEND_MULTIPLE
        val first = FixtureAudioProvider.uri(instrumentation.context.packageName, action)

        verifySharedAudio(action, "Send two fixture files") {
            val imported = sharedCache.listFiles().orEmpty().toSet() - before
            assertEquals("Only one audio file should be copied", 1, imported.size)
            val file = imported.single()
            assertEquals(first.lastPathSegment, ShareAudioCache.displayNameFromPath(file.path))
            assertEquals(FixtureAudioProvider.WAVE_BYTES.toLong(), file.length())
        }
    }

    private fun verifySharedAudio(action: String, button: String, verifyImport: () -> Unit = {}) {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        val target = instrumentation.targetContext
        val fixture = instrumentation.context
        val uris = buildList {
            add(FixtureAudioProvider.uri(fixture.packageName, action))
            if (action == Intent.ACTION_SEND_MULTIPLE) add(FixtureAudioProvider.secondUri(fixture.packageName))
        }
        assertTrue("Fixture provider must have a different UID", fixture.applicationInfo.uid != Process.myUid())
        for (uri in uris) {
            assertEquals(
                PackageManager.PERMISSION_DENIED,
                target.checkUriPermission(uri, Process.myPid(), Process.myUid(), Intent.FLAG_GRANT_READ_URI_PERMISSION),
            )
        }
        DeviceUi(instrumentation).use { ui ->
            ui.launchFixture(target.packageName)
            ui.tap(button)
            // The offline fixture has no credentials. Direct processing must
            // reach the local credential check without another interaction.
            ui.requireLabel("Key missing", "Schlüssel fehlt")
            for (uri in uris) {
                assertEquals(
                    PackageManager.PERMISSION_GRANTED,
                    target.checkUriPermission(
                        uri,
                        Process.myPid(),
                        Process.myUid(),
                        Intent.FLAG_GRANT_READ_URI_PERMISSION,
                    ),
                )
            }
            verifyImport()
            ui.shell("input keyevent KEYCODE_BACK")
            assertEquals(fixture.packageName, ui.requireActiveLabel(button).packageName?.toString())
        }
    }
}
