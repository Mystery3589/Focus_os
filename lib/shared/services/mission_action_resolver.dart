import 'package:flutter/widgets.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../models/focus_session.dart';
import '../models/quest.dart';

/// Shared resolver for the primary mission CTA (Start/Resume/Open/Locked/etc.).
///
/// This keeps CTA labels/icons/behaviors consistent between the Missions list
/// and the mission details popup.
class MissionActionResolver {
  static MissionPrimaryCta primaryCta({
    required Quest quest,
    required bool allowStart,
    required String? myDeviceId,
    required FocusOpenSession? sessionForQuest,
    required FocusOpenSession? blockingSession,
  }) {
    if (!allowStart) {
      return const MissionPrimaryCta(
        label: 'Locked',
        icon: LucideIcons.lock,
        kind: MissionPrimaryCtaKind.disabled,
        enabled: false,
        disabledReason: 'This mission is a parent container. Start focus on a sub-mission instead.',
      );
    }

    final s = sessionForQuest;
    final status = s?.status;
    final isRunning = status == 'running';
    final isPaused = status == 'paused';
    final isAbandoned = status == 'abandoned';

    final sDeviceId = s?.deviceId;
    final ownedByOtherDevice = isRunning && myDeviceId != null && sDeviceId != null && sDeviceId != myDeviceId;

    final isOtherMissionOpen = blockingSession != null && blockingSession.questId != quest.id;

    if (isOtherMissionOpen) {
      return MissionPrimaryCta(
        label: 'Locked',
        icon: LucideIcons.lock,
        kind: MissionPrimaryCtaKind.openBlockingMission,
        enabled: true,
        blockingQuestId: blockingSession.questId,
        disabledReason: null,
      );
    }

    if (ownedByOtherDevice) {
      return MissionPrimaryCta(
        label: 'Continue here',
        icon: LucideIcons.arrowRight,
        kind: MissionPrimaryCtaKind.takeoverAndOpenFocus,
        enabled: true,
        sessionId: s!.id,
        disabledReason: null,
      );
    }

    if (isRunning) {
      return MissionPrimaryCta(
        label: 'Open Focus',
        icon: LucideIcons.externalLink,
        kind: MissionPrimaryCtaKind.openFocus,
        enabled: true,
        disabledReason: null,
      );
    }

    if (isPaused) {
      return MissionPrimaryCta(
        label: 'Resume Focus',
        icon: LucideIcons.play,
        kind: MissionPrimaryCtaKind.startOrResumeAndOpenFocus,
        enabled: true,
        disabledReason: null,
      );
    }

    if (isAbandoned) {
      return MissionPrimaryCta(
        label: 'Rejoin',
        icon: LucideIcons.play,
        kind: MissionPrimaryCtaKind.startOrResumeAndOpenFocus,
        enabled: true,
        disabledReason: null,
      );
    }

    return MissionPrimaryCta(
      label: 'Start Focus',
      icon: LucideIcons.play,
      kind: MissionPrimaryCtaKind.startOrResumeAndOpenFocus,
      enabled: true,
      disabledReason: null,
    );
  }
}

enum MissionPrimaryCtaKind {
  /// CTA is not actionable (e.g., parent mission container).
  disabled,

  /// Open the current mission in the Focus screen.
  openFocus,

  /// Take over a running session from another device, then open Focus.
  takeoverAndOpenFocus,

  /// Start/resume focus for the mission, then open Focus.
  startOrResumeAndOpenFocus,

  /// Another mission is currently open; open that blocking mission instead.
  openBlockingMission,
}

class MissionPrimaryCta {
  final String label;
  final IconData icon;
  final MissionPrimaryCtaKind kind;
  final bool enabled;

  /// Session id for takeover flows.
  final String? sessionId;

  /// Quest id for the blocking mission, when locked.
  final String? blockingQuestId;

  /// Optional reason (for disabled CTA).
  final String? disabledReason;

  const MissionPrimaryCta({
    required this.label,
    required this.icon,
    required this.kind,
    required this.enabled,
    this.sessionId,
    this.blockingQuestId,
    this.disabledReason,
  });
}
