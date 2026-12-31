package org.rsapps.rewizyta

import android.Manifest
import android.app.Activity
import android.app.role.RoleManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * The call-screening role for `AndroidCallerCardRoleService` in Dart. The answers are the names of
 * its `CallerCardAccess` values.
 */
class CallerCardRole(private val activity: Activity) {
    /** The `request` whose dialog is open. */
    private var pending: MethodChannel.Result? = null

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, CHANNEL).setMethodCallHandler(::handle)
    }

    /** Null on a phone that cannot show the card. */
    private fun roles(): RoleManager? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        return activity.getSystemService(RoleManager::class.java)
            ?.takeIf { it.isRoleAvailable(RoleManager.ROLE_CALL_SCREENING) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "access" -> result.success(access())
            "request" -> request(result)
            "openSettings" -> {
                openSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun access(): String {
        val roles = roles() ?: return "unsupported"
        return when {
            !roles.isRoleHeld(RoleManager.ROLE_CALL_SCREENING) -> "off"
            activity.checkSelfPermission(Manifest.permission.READ_CONTACTS) !=
                PackageManager.PERMISSION_GRANTED -> "withoutContacts"
            else -> "on"
        }
    }

    private fun request(result: MethodChannel.Result) {
        val roles = roles()
        if (roles == null || pending != null || roles.isRoleHeld(RoleManager.ROLE_CALL_SCREENING)) {
            result.success(access())
            return
        }
        pending = result
        try {
            activity.startActivityForResult(
                roles.createRequestRoleIntent(RoleManager.ROLE_CALL_SCREENING),
                REQUEST,
            )
        } catch (error: Exception) {
            pending = null
            result.success(access())
        }
    }

    /** The dialog closed. What was chosen is read from the role, not from the result code. */
    fun onActivityResult(requestCode: Int) {
        if (requestCode != REQUEST) return
        val result = pending ?: return
        pending = null
        result.success(access())
    }

    private fun openSettings() {
        try {
            activity.startActivity(Intent(Settings.ACTION_MANAGE_DEFAULT_APPS_SETTINGS))
        } catch (error: ActivityNotFoundException) {
            // The phone has no such screen.
        }
    }

    private companion object {
        const val CHANNEL = "org.rsapps.rewizyta/caller_card_role"

        /** Below 65536, apart from the plugins' own codes. */
        const val REQUEST = 12801
    }
}
