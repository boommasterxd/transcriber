package com.transcriber.app

/** Operations shared by the input method and the narrower, commit-only overlay. */
interface DictationEditor {
    val sessionId: String
    val canInsert: Boolean

    fun accepts(candidate: String?): Boolean
    fun invalidate()
    fun state(microphoneGranted: Boolean): Map<String, Any>
    fun write(text: String, composing: Boolean): Boolean
    fun clearComposition(): Boolean
}
