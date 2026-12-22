package com.transcriber.app

import android.os.IBinder

internal object AudioImportProtocol {
    const val descriptor = "com.transcriber.app.AudioImportService"
    const val metadata = IBinder.FIRST_CALL_TRANSACTION
    const val mimeType = metadata + 1
    const val open = metadata + 2
    const val response = metadata + 3
}
