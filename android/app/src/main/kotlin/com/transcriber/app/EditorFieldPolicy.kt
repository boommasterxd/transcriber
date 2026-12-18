package com.transcriber.app

import android.text.InputType
import android.view.inputmethod.EditorInfo

/** Classifies editor metadata without reading any surrounding field text. */
object EditorFieldPolicy {
    private const val MAX_IDENTIFIER_LENGTH = 1024
    private val protectedName = Regex(
        "password|passwd|passcode|onetime(code|pass)|2fa|twofactor|totp|hotp|" +
            "(verification|security|auth|sms|login)code|cc(number|csc)",
    )

    // Match desktop/field_identifier.h on ASCII identifiers, including login2OTP.
    private val shortToken = Regex("(^|[^a-zA-Z]|(?<=[a-z])(?=[A-Z]))(?i:otp|pin|mfa)")
    private val separators = Regex("[^a-zA-Z0-9]")

    fun hasCaret(info: EditorInfo?): Boolean =
        info != null && info.initialSelStart >= 0 && info.initialSelStart == info.initialSelEnd

    fun isSupported(editorInfo: EditorInfo?): Boolean = editorInfo?.let {
        isSupported(it.inputType, it.imeOptions) && !isProtectedName(it.fieldName)
    } ?: false

    internal fun isProtectedName(name: String?): Boolean {
        if (name.isNullOrEmpty()) return false
        return name.length > MAX_IDENTIFIER_LENGTH || shortToken.containsMatchIn(name) ||
            protectedName.containsMatchIn(name.replace(separators, "").lowercase())
    }

    fun isSupported(inputType: Int, imeOptions: Int): Boolean {
        val isText = inputType != InputType.TYPE_NULL &&
            inputType and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_TEXT
        val blocksPersonalizedLearning =
            imeOptions and EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING != 0
        return isText && !blocksPersonalizedLearning &&
            !isPassword(inputType)
    }

    private fun isPassword(inputType: Int): Boolean {
        val variation = inputType and InputType.TYPE_MASK_VARIATION
        return variation == InputType.TYPE_TEXT_VARIATION_PASSWORD ||
            variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD ||
            variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
    }
}
