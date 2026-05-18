package com.example.focus_flutter

import android.content.Context
import android.content.SharedPreferences

internal object FocusShieldPrefs {
  private const val PREFS = "disciplo_focus_shield"

  private const val KEY_ENABLED = "enabled"
  private const val KEY_FOCUS_ACTIVE = "focusActive"
  private const val KEY_BLOCK_NOTIFS = "blockNotificationsDuringFocus"
  private const val KEY_BLOCKED_NOTIF_PKGS = "blockedNotificationPackages"
  private const val KEY_BLOCK_APPS = "blockAppsDuringFocus"
  private const val KEY_ALLOWED_APP_PKGS = "allowedAppPackages"

  private fun prefs(ctx: Context): SharedPreferences {
    return ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
  }

  fun setFocusActive(ctx: Context, active: Boolean) {
    prefs(ctx).edit().putBoolean(KEY_FOCUS_ACTIVE, active).apply()
  }

  fun applyConfig(
    ctx: Context,
    enabled: Boolean,
    blockNotifs: Boolean,
    blockedNotifPkgs: Set<String>,
    blockApps: Boolean,
    allowedAppPkgs: Set<String>,
  ) {
    prefs(ctx).edit()
      .putBoolean(KEY_ENABLED, enabled)
      .putBoolean(KEY_BLOCK_NOTIFS, blockNotifs)
      .putStringSet(KEY_BLOCKED_NOTIF_PKGS, blockedNotifPkgs)
      .putBoolean(KEY_BLOCK_APPS, blockApps)
      .putStringSet(KEY_ALLOWED_APP_PKGS, allowedAppPkgs)
      .apply()
  }

  data class Snapshot(
    val enabled: Boolean,
    val focusActive: Boolean,
    val blockNotificationsDuringFocus: Boolean,
    val blockedNotificationPackages: Set<String>,
    val blockAppsDuringFocus: Boolean,
    val allowedAppPackages: Set<String>,
  )

  fun snapshot(ctx: Context): Snapshot {
    val p = prefs(ctx)
    return Snapshot(
      enabled = p.getBoolean(KEY_ENABLED, false),
      focusActive = p.getBoolean(KEY_FOCUS_ACTIVE, false),
      blockNotificationsDuringFocus = p.getBoolean(KEY_BLOCK_NOTIFS, true),
      blockedNotificationPackages = (p.getStringSet(KEY_BLOCKED_NOTIF_PKGS, emptySet()) ?: emptySet()).filter { it.isNotBlank() }.toSet(),
      blockAppsDuringFocus = p.getBoolean(KEY_BLOCK_APPS, false),
      allowedAppPackages = (p.getStringSet(KEY_ALLOWED_APP_PKGS, emptySet()) ?: emptySet()).filter { it.isNotBlank() }.toSet(),
    )
  }
}
