import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import 'package:shared_preferences/shared_preferences.dart';

import '../db/database.dart';
import '../storage/preference_keys.dart';
import '../sync/ledger_mode_hint.dart';
import '../workspace/workspace_access_repository.dart';
import '../workspace/workspace_context.dart';

/// Offsets are measured from the scheduled instant, never from delivery.
/// No repeat at the exact cutoff, even if the automatic miss sweep runs late.
List<int> repeatOffsets({required int interval, required int deadline}) {
  if (interval < 1 || deadline <= interval || deadline > 1439) return const [];
  return [
    for (var minute = interval; minute < deadline; minute += interval) minute,
  ];
}

Future<List<int>> readRepeatOffsets(WorkspaceContext context) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final owner = context.ownerUserId;
  final interval = prefs.getInt(repeatMinutesPreferenceKey(owner)) ?? 0;
  if (interval <= 0 ||
      prefs.getBool(autoMissEnabledPreferenceKey(owner)) == false) {
    return const [];
  }
  if (!context.isLocal &&
      !(await LedgerModeHint.read() == true &&
          await LedgerModeHint.readRecordedMiss())) {
    return const [];
  }
  return repeatOffsets(
    interval: interval,
    deadline:
        prefs.getInt(autoMissDelayPreferenceKey(owner)) ??
        autoMissDefaultDelayMinutes,
  );
}

class ScheduleReminderChoice {
  ScheduleReminderChoice({
    this.enabled = true,
    List<int> followUpMinutes = const [],
  }) : followUpMinutes = List.unmodifiable(_checkedMinutes(followUpMinutes));
  final bool enabled;
  final List<int> followUpMinutes;
  static List<int> _checkedMinutes(List<int> minutes) {
    if (minutes.any((minute) => minute <= 0)) {
      throw ArgumentError('Follow-ups must be after the planned time');
    }
    return minutes.toSet().toList()..sort();
  }

  Map<String, Object> toJson() => {
    'enabled': enabled,
    'followUpMinutes': followUpMinutes,
  };
}

class ReminderPreferences {
  ReminderPreferences({
    this.fullDetails = true,
    this.repeats = const [],
    Map<String, ScheduleReminderChoice> schedules = const {},
  }) : schedules = Map.unmodifiable(schedules);
  final bool fullDetails;
  final Map<String, ScheduleReminderChoice> schedules;
  final List<int> repeats;
  late final _defaultChoice = ScheduleReminderChoice(followUpMinutes: repeats);

  ScheduleReminderChoice choiceFor(String? scheduleId) {
    final choice = schedules[scheduleId];
    if (choice == null) return _defaultChoice;
    if (repeats.isEmpty || !choice.enabled) return choice;
    return _defaultChoice;
  }

  Map<String, Object> toJson() => {
    'fullDetails': fullDetails,
    if (repeats.isNotEmpty) 'repeatOffsets': repeats,
    'schedules': {
      for (final id in schedules.keys.toList()..sort())
        id: schedules[id]!.toJson(),
    },
  };
}

class ReminderPreferencesRepository {
  const ReminderPreferencesRepository({
    required this.database,
    required this.access,
    required this.context,
  });
  final AppDatabase database;
  final WorkspaceAccessRepository access;
  final WorkspaceContext context;

  Future<ReminderPreferences> load() => access.withGrant(context, () async {
    final settings =
        await (database.select(database.deviceReminderSettings)
              ..where((row) => row.workspaceId.equals(context.workspaceId)))
            .getSingleOrNull();
    final rows = await (database.select(
      database.deviceScheduleReminders,
    )..where((row) => row.workspaceId.equals(context.workspaceId))).get();
    return ReminderPreferences(
      fullDetails: settings?.fullDetails ?? true,
      repeats: await readRepeatOffsets(context),
      schedules: {
        for (final row in rows)
          row.scheduleId: ScheduleReminderChoice(
            enabled: row.enabled,
            followUpMinutes: List<int>.from(
              jsonDecode(row.followUpMinutesJson) as List,
            ),
          ),
      },
    );
  });

  Future<void> setFullDetails(
    bool fullDetails, {
    void Function()? requireInterfaceAccess,
  }) => access.withGrant(context, () async {
    requireInterfaceAccess?.call();
    await database
        .into(database.deviceReminderSettings)
        .insertOnConflictUpdate(
          DeviceReminderSettingsCompanion.insert(
            workspaceId: context.workspaceId,
            fullDetails: Value(fullDetails),
          ),
        );
  });

  Future<void> setSchedule(String scheduleId, ScheduleReminderChoice choice) =>
      access.withGrant(context, () async {
        final schedule = await database.schedulesDao.getById(scheduleId);
        final pill = schedule == null
            ? null
            : await database.pillsDao.getById(schedule.pillId);
        final person = pill == null
            ? null
            : await database.profilesDao.getById(pill.profileId);
        if (schedule == null ||
            schedule.isDeleted ||
            pill == null ||
            pill.isDeleted ||
            person == null ||
            person.isDeleted ||
            person.userId != context.ownerUserId) {
          throw const WorkspaceAccessFailure(
            WorkspaceAccessFailureCode.wrongPerson,
          );
        }
        await database
            .into(database.deviceScheduleReminders)
            .insertOnConflictUpdate(
              DeviceScheduleRemindersCompanion.insert(
                workspaceId: context.workspaceId,
                scheduleId: scheduleId,
                enabled: Value(choice.enabled),
                followUpMinutesJson: Value(jsonEncode(choice.followUpMinutes)),
              ),
            );
      });
}
