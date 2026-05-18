// Facade for platform-specific distraction-control integrations.
//
// - Android: uses a platform channel to configure NotificationListenerService + AccessibilityService.
// - Windows: best-effort, in-process “soft” focus guard (can bring Disciplo to front, but cannot truly block apps).
// - Web/other: no-op.

export 'focus_shield_service_stub.dart'
    if (dart.library.io) 'focus_shield_service_io.dart';
