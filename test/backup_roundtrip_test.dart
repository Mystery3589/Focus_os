import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/finance.dart';
import 'package:focus_flutter/shared/models/mission_workout_plan.dart';
import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/models/user_event.dart';
import 'package:focus_flutter/shared/models/user_stats.dart';

void main() {
  test('UserStats JSON roundtrip (backup payload) does not throw', () {
    final original = UserStats.initial().copyWith(
      name: 'Tester',
      level: 3,
      gold: 123,
      quests: [
        Quest(
          id: 'q_workout_1',
          title: 'Full body quick',
          description: 'Move with intent.',
          reward: '80 pts',
          progress: 0,
          difficulty: 'B',
          priority: 'B',
          expiry: '',
          expReward: 80,
          statPointsReward: 0,
          active: false,
          completed: false,
          domain: 'body',
          workoutPlan: const MissionWorkoutPlan(
            exercises: [
              MissionWorkoutExercise(name: 'Squats', sets: 3, reps: 12, secondsPerSet: 45),
              MissionWorkoutExercise(name: 'Push-ups', sets: 3, reps: 10, secondsPerSet: 45),
            ],
          ),
          expectedMinutes: 10,
          createdAt: 1,
        ),
      ],
      finance: FinanceState(
        accounts: const [
          FinanceAccount(
            id: 'acc1',
            name: 'Checking',
            type: FinanceAccountType.bank,
            currency: 'USD',
            balanceMinor: 12345,
            institution: 'Focus Bank',
            notes: 'Primary account',
            archivedAtMs: null,
          ),
          FinanceAccount(
            id: 'acc2',
            name: 'Credit Card',
            type: FinanceAccountType.debt,
            currency: 'USD',
            balanceMinor: 5000,
            institution: 'Focus Card',
            notes: null,
            archivedAtMs: null,
          ),
        ],
        transactions: const [
          FinanceTransaction(
            id: 't1',
            kind: FinanceTransactionKind.expense,
            amountMinor: 2500,
            currency: 'USD',
            atMs: 8,
            accountId: 'acc1',
            fromAccountId: null,
            toAccountId: null,
            categoryId: 'cat1',
            note: 'Groceries',
          ),
        ],
        categories: const [
          FinanceCategory(
            id: 'cat1',
            name: 'Food',
            kind: FinanceTransactionKind.expense,
            colorValue: 0xFF00FF00,
            icon: 'utensils',
          ),
        ],
        budgets: const [
          FinanceBudget(
            id: 'b1',
            categoryId: 'cat1',
            period: FinanceBudgetPeriod.monthly,
            limitMinor: 200000,
            currency: 'USD',
            startsAtMs: 9,
          ),
        ],
        goals: const [
          FinanceGoal(
            id: 'g1',
            type: FinanceGoalType.netWorth,
            targetMinor: 1000000,
            currency: 'USD',
            createdAtMs: 10,
            dueAtMs: 11,
            archivedAtMs: null,
          ),
        ],
        employment: const EmploymentState(
          status: EmploymentStatus.employed,
          employer: 'Acme',
          role: 'Engineer',
          payMinor: 500000,
          payCurrency: 'USD',
          payPeriod: EmploymentPayPeriod.monthly,
          startedAtMs: 12,
          updatedAtMs: 13,
        ),
        baseCurrency: 'USD',
        fxRates: const [],
      ),
      notes: const [
        NoteEntry(
          id: 'n1',
          title: 'Hello',
          body: 'World',
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      ],
      diary: const [
        DiaryEntry(
          id: 'd1',
          date: '2026-01-02',
          body: 'Entry',
          createdAtMs: 3,
          updatedAtMs: 4,
        ),
      ],
      customAchievements: const [
        CustomAchievement(
          id: 'a1',
          title: 'Ship it',
          description: 'Finish the feature',
          reward: Reward(xp: 10, gold: 5),
          createdAtMs: 5,
          completedAtMs: 6,
          rewardClaimedAtMs: 7,
        ),
      ],
      distractionControls: const DistractionControlSettings(
        enabled: true,
        blockNotificationsDuringFocus: true,
        blockedNotificationPackages: ['com.instagram.android'],
        blockAppsDuringFocus: true,
        allowedAppPackages: ['com.example.focus_flutter'],
      ),
      ui: const UiSettings(fullscreen: true),
      userEvents: [
        UserEvent(
          id: 'evt1',
          title: 'All-day repeating',
          notes: 'backup test',
          startAtMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
          allDay: true,
          remind: true,
          remindMinutesBefore: 60,
          allDayReminderMinutesSinceMidnight: 9 * 60 + 30,
          frequency: UserEventFrequency.weekly,
          repeatEndCount: 5,
          repeatEndAtMs: DateTime(2026, 2, 1).millisecondsSinceEpoch,
        ),
      ],
    );

    final json = original.toJson();
    final restored = UserStats.fromJson(json);

    expect(restored.name, 'Tester');
    expect(restored.level, 3);
    expect(restored.gold, 123);
    expect(restored.quests, isA<List>());
    expect(restored.focus.openSessions, isA<List>());

    expect(restored.quests.where((q) => q.id == 'q_workout_1'), isNotEmpty);
    final workoutQuest = restored.quests.firstWhere((q) => q.id == 'q_workout_1');
    expect(workoutQuest.workoutPlan, isNotNull);
    expect(workoutQuest.workoutPlan!.exercises.length, 2);
    expect(workoutQuest.workoutPlan!.exercises.first.name, 'Squats');

    expect(restored.notes.length, 1);
    expect(restored.notes.first.title, 'Hello');
    expect(restored.diary.length, 1);
    expect(restored.diary.first.date, '2026-01-02');

    expect(restored.customAchievements.length, 1);
    expect(restored.customAchievements.first.reward.xp, 10);

    expect(restored.distractionControls.enabled, true);
    expect(restored.distractionControls.blockedNotificationPackages, contains('com.instagram.android'));
    expect(restored.ui.fullscreen, true);

    expect(restored.finance.accounts.length, 2);
    expect(restored.finance.accounts.first.name, 'Checking');
    expect(restored.finance.accounts.first.balanceMinor, 12345);
    expect(restored.finance.transactions.length, 1);
    expect(restored.finance.transactions.first.amountMinor, 2500);
    expect(restored.finance.categories.length, 1);
    expect(restored.finance.budgets.length, 1);
    expect(restored.finance.goals.length, 1);
    expect(restored.finance.employment.status, EmploymentStatus.employed);

    expect(restored.userEvents.length, 1);
    expect(restored.userEvents.first.id, 'evt1');
    expect(restored.userEvents.first.allDayReminderMinutesSinceMidnight, 9 * 60 + 30);
    expect(restored.userEvents.first.repeatEndCount, 5);
  });
}
