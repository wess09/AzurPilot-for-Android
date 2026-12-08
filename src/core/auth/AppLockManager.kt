package com.azurpilot.ghio.core.auth

import android.content.Context
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import timber.log.Timber

/**
 * 系统原生生物识别 / 锁屏凭据应用锁管理器：退后台或熄屏后锁定，仅在设备存在系统锁屏时强制验证。
 *
 * Native biometric / device-credential app lock: relocks when backgrounded or screened off, and
 * bypasses gracefully if no device credential is enrolled.
 */
class AppLockManager(private val enabledProvider: () -> Boolean) {
    private val _isUnlocked = MutableStateFlow(false)
    val isUnlocked: StateFlow<Boolean> = _isUnlocked.asStateFlow()

    @Volatile
    var isAuthenticating: Boolean = false
        private set

    fun canAuthenticate(context: Context): Boolean {
        val result = runCatching {
            BiometricManager.from(context).canAuthenticate(AUTHENTICATORS)
        }.onFailure { Timber.w(it, "App lock capability check failed") }.getOrNull()
        return result == BiometricManager.BIOMETRIC_SUCCESS
    }

    fun isLockRequired(context: Context): Boolean = enabledProvider() && canAuthenticate(context)

    fun markUnlocked() {
        _isUnlocked.value = true
    }

    fun lock() {
        _isUnlocked.value = false
    }

    fun authenticate(
        activity: FragmentActivity,
        title: String,
        subtitle: String,
        onSuccess: () -> Unit,
        onError: ((errorCode: Int, errString: CharSequence) -> Unit)? = null,
        onCancel: (() -> Unit)? = null,
    ) {
        if (!isLockRequired(activity)) {
            markUnlocked()
            onSuccess()
            return
        }
        if (activity.isFinishing || activity.isDestroyed || isAuthenticating) return

        isAuthenticating = true
        val executor = ContextCompat.getMainExecutor(activity)
        val prompt = BiometricPrompt(
            activity,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    super.onAuthenticationSucceeded(result)
                    isAuthenticating = false
                    markUnlocked()
                    onSuccess()
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    super.onAuthenticationError(errorCode, errString)
                    isAuthenticating = false
                    when (errorCode) {
                        BiometricPrompt.ERROR_NO_DEVICE_CREDENTIAL -> {
                            Timber.w("App lock: no usable device credential at prompt time, unlocking")
                            markUnlocked()
                            onSuccess()
                        }
                        BiometricPrompt.ERROR_USER_CANCELED,
                        BiometricPrompt.ERROR_NEGATIVE_BUTTON,
                        BiometricPrompt.ERROR_CANCELED -> onCancel?.invoke()
                        else -> {
                            Timber.w("BiometricPrompt error code=%d msg=%s", errorCode, errString)
                            onError?.invoke(errorCode, errString) ?: onCancel?.invoke()
                        }
                    }
                }
            },
        )

        val promptInfo = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setAllowedAuthenticators(AUTHENTICATORS)
            .build()

        try {
            prompt.authenticate(promptInfo)
        } catch (e: Exception) {
            isAuthenticating = false
            Timber.e(e, "Failed to launch BiometricPrompt")
            onError?.invoke(-1, e.message.orEmpty()) ?: onCancel?.invoke()
        }
    }

    private companion object {
        val AUTHENTICATORS =
            BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.DEVICE_CREDENTIAL
    }
}
