package com.example.focus_flutter

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class DisciploNotificationListenerService : NotificationListenerService() {
  override fun onNotificationPosted(sbn: StatusBarNotification?) {
    if (sbn == null) return

    val snap = FocusShieldPrefs.snapshot(this)
    if (!snap.enabled) return
    if (!snap.focusActive) return
    if (!snap.blockNotificationsDuringFocus) return

    val pkg = sbn.packageName ?: return
    if (!snap.blockedNotificationPackages.contains(pkg)) return

    try {
      // Cancel the notification immediately.
      cancelNotification(sbn.key)
    } catch (_: Throwable) {
      // Best-effort.
    }
  }
}
