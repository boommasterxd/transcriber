package com.transcriber.app

import android.text.InputType
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class EditorFieldPolicyTest {
    @Test
    fun permitsEditableInputsButBlocksPasswordsAndAuthenticationCodes() {
        listOf(
            InputType.TYPE_CLASS_TEXT,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_WEB_EDIT_TEXT,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS,
            InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_FLAG_DECIMAL,
            InputType.TYPE_CLASS_PHONE,
            InputType.TYPE_CLASS_DATETIME or InputType.TYPE_DATETIME_VARIATION_DATE,
        ).forEach { assertTrue(EditorFieldPolicy.supportsInput(it)) }
        assertFalse(EditorFieldPolicy.supportsInput(InputType.TYPE_NULL))
        assertFalse(EditorFieldPolicy.isProtectedName("shippingAddress"))
        listOf(
            "sms_otp", "loginOtp", "verificationCode", "2fa-code", "mfa", "one-time-code",
            "login2OTP", "user3pin", "loginOtP", "auth_code", "pass_wOrd", "passwort", "sicherheitscode",
        ).forEach {
            assertTrue(EditorFieldPolicy.isProtectedName(it))
        }
        val sensitiveFields = listOf(
            InputType.TYPE_CLASS_NUMBER or InputType.TYPE_NUMBER_VARIATION_PASSWORD,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD,
            InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD,
        )
        sensitiveFields.forEach { assertFalse(EditorFieldPolicy.supportsInput(it)) }
    }
}
