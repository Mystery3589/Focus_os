package com.example.focus_flutter

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.AccessibilityServiceInfo
import android.content.Intent
import android.os.SystemClock
import android.view.accessibility.AccessibilityEvent

class DisciploAccessibilityService : AccessibilityService() {
  private var lastBlockedAtMs: Long = 0
  private var lastBlockedPkg: String? = null

  private fun alwaysAllowedPackages(selfPackage: String): Set<String> {
    return setOf(
      selfPackage,
      "com.android.systemui",
      "com.google.android.permissioncontroller",
      "com.android.settings",
    )
  }

  override fun onServiceConnected() {
    super.onServiceConnected()
    val info = AccessibilityServiceInfo()
    info.eventTypes = AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED or AccessibilityEvent.TYPE_WINDOWS_CHANGED
    info.feedbackType = AccessibilityServiceInfo.FEEDBACK_GENERIC
    info.notificationTimeout = 120
    // We don't retrieve window content; we only need package names.
    info.flags = AccessibilityServiceInfo.DEFAULT
    serviceInfo = info
  }

  override fun onAccessibilityEvent(event: AccessibilityEvent?) {
    if (event == null) return

    val snap = FocusShieldPrefs.snapshot(this)
    if (!snap.enabled) return
    if (!snap.focusActive) return
    if (!snap.blockAppsDuringFocus) return

    val pkg = event.packageName?.toString() ?: return
    val selfPkg = packageName

    // Always allow our own app + some system surfaces.
    if (alwaysAllowedPackages(selfPkg).contains(pkg)) return

    // If user configured an allow-list, only those are allowed.
    if (snap.allowedAppPackages.contains(pkg)) return

    // Throttle to avoid rapid loops.
    val now = SystemClock.elapsedRealtime()
    if (lastBlockedPkg == pkg && (now - lastBlockedAtMs) < 1500) return
    lastBlockedAtMs = now
    lastBlockedPkg = pkg

    try {
      val intent: Intent? = packageManager.getLaunchIntentForPackage(selfPkg)
      if (intent != null) {
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        intent.addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP)
        intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)
        startActivity(intent)
      }
    } catch (_: Throwable) {
      // Best-effort.
    }
  }

  override fun onInterrupt() {
    // No-op.
  }
}
