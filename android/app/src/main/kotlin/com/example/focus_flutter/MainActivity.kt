package com.example.focus_flutter

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

import android.content.Intent
import android.provider.Settings
import android.util.Log

import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
	private fun setupFocusShieldChannel(flutterEngine: FlutterEngine) {
		val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "disciplo/focus_shield")
		channel.setMethodCallHandler { call, result ->
			try {
				when (call.method) {
					"applyConfig" -> {
						@Suppress("UNCHECKED_CAST")
						val args = call.arguments as? Map<String, Any?>
						val enabled = (args?.get("enabled") as? Boolean) ?: false
						val blockNotifs = (args?.get("blockNotificationsDuringFocus") as? Boolean) ?: true
						@Suppress("UNCHECKED_CAST")
						val blocked = (args?.get("blockedNotificationPackages") as? List<String>)
							?.map { it.trim() }
							?.filter { it.isNotEmpty() }
							?.toSet() ?: emptySet()
						val blockApps = (args?.get("blockAppsDuringFocus") as? Boolean) ?: false
						@Suppress("UNCHECKED_CAST")
						val allowed = (args?.get("allowedAppPackages") as? List<String>)
							?.map { it.trim() }
							?.filter { it.isNotEmpty() }
							?.toSet() ?: emptySet()

						FocusShieldPrefs.applyConfig(
							ctx = applicationContext,
							enabled = enabled,
							blockNotifs = blockNotifs,
							blockedNotifPkgs = blocked,
							blockApps = blockApps,
							allowedAppPkgs = allowed,
						)
						result.success(null)
					}
					"setFocusActive" -> {
						@Suppress("UNCHECKED_CAST")
						val args = call.arguments as? Map<String, Any?>
						val active = (args?.get("active") as? Boolean) ?: false
						FocusShieldPrefs.setFocusActive(applicationContext, active)
						result.success(null)
					}
					"openNotificationListenerSettings" -> {
						val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
						intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
						startActivity(intent)
						result.success(null)
					}
					"openAccessibilitySettings" -> {
						val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
						intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
						startActivity(intent)
						result.success(null)
					}
					else -> result.notImplemented()
				}
			} catch (t: Throwable) {
				Log.e("FocusShield", "MethodChannel error", t)
				result.error("error", t.message, null)
			}
		}
	}

	override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
		// Prefer the default embedding behavior (it may do more than just plugins depending on Flutter version),
		// but guard it: some plugins can throw NoClassDefFoundError (a Throwable) during class loading.
		//
		// IMPORTANT: Only fall back to manual registration when the default path fails.
		// Calling both will cause "Attempted to register plugin ... but it was already registered" warnings.
		try {
			super.configureFlutterEngine(flutterEngine)
		} catch (t: Throwable) {
			Log.e("MainActivity", "Default plugin registration failed; falling back to safe registrant", t)
			AppPluginRegistrant.registerWith(flutterEngine)
		}

		setupFocusShieldChannel(flutterEngine)
	}
}
