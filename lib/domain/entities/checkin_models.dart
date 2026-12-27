import '../../core/utils/date_utils.dart';

/// Class seat configuration for homework submission check-in mode.
class ClassSeatConfig {
  const ClassSeatConfig({
    this.seatCount = defaultSeatCount,
    this.excludedSeats = const <int>[],
  });

  static const int minSeatCount = 1;
  static const int maxSeatCount = 200;
  static const int defaultSeatCount = 50;

  /// Total seat numbers in class (1..seatCount).
  final int seatCount;

  /// Sorted unique seat numbers excluded from registration (e.g. empty desks / long-term absent).
  final List<int> excludedSeats;

  bool get isDefault => seatCount == defaultSeatCount && excludedSeats.isEmpty;

  Set<int> get excludedSet => excludedSeats.toSet();

  /// Active seats participating in daily registration (1..seatCount excluding [excludedSeats]).
  List<int> get activeSeats {
    final excluded = excludedSet;
    return <int>[
      for (var i = 1; i <= seatCount; i++)
        if (!excluded.contains(i)) i,
    ];
  }

  ClassSeatConfig copyWith({
    int? seatCount,
    Iterable<int>? excludedSeats,
  }) {
    final nextCount = (seatCount ?? this.seatCount).clamp(
      minSeatCount,
      maxSeatCount,
    );
    final rawExcluded = excludedSeats ?? this.excludedSeats;
    final cleanExcluded = _cleanSeatList(rawExcluded, maxSeat: nextCount);
    return ClassSeatConfig(
      seatCount: nextCount,
      excludedSeats: cleanExcluded,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'seatCount': seatCount,
    'excludedSeats': excludedSeats,
  };

  factory ClassSeatConfig.fromJson(dynamic raw) {
    if (raw is! Map) return const ClassSeatConfig();
    final rawCount = raw['seatCount'];
    final parsedCount = rawCount is num
        ? rawCount.toInt()
        : (int.tryParse(rawCount?.toString() ?? '') ?? defaultSeatCount);
    final seatCount = parsedCount.clamp(minSeatCount, maxSeatCount);
    final excluded = _parseSeatList(raw['excludedSeats'], maxSeat: seatCount);
    return ClassSeatConfig(seatCount: seatCount, excludedSeats: excluded);
  }
}

/// Per-date check-in record: students on leave + explicitly registered items +
/// per-homework missing seat lists.
class DayCheckinRecord {
  const DayCheckinRecord({
    this.leaveSeats = const <int>[],
    this.missingByItem = const <String, List<int>>{},
    this.registeredItems = const <String>[],
  });

  /// Sorted unique seat numbers marked on leave for this date.
  final List<int> leaveSeats;

  /// Homework itemId -> sorted unique seat numbers missing this assignment.
  final Map<String, List<int>> missingByItem;

  /// Sorted unique homework itemIds explicitly confirmed for check-in display.
  final List<String> registeredItems;

  bool get isEmpty =>
      leaveSeats.isEmpty && missingByItem.isEmpty && registeredItems.isEmpty;

  bool isItemRegistered(String itemId) =>
      registeredItems.contains(itemId) ||
      (missingByItem[itemId]?.isNotEmpty ?? false);

  List<int> missingFor(String itemId) =>
      missingByItem[itemId] ?? const <int>[];

  DayCheckinRecord copyWith({
    Iterable<int>? leaveSeats,
    Map<String, List<int>>? missingByItem,
    Iterable<String>? registeredItems,
  }) {
    final cleanLeave = leaveSeats != null
        ? _cleanSeatList(leaveSeats)
        : this.leaveSeats;
    final cleanMissing = missingByItem ?? this.missingByItem;
    final cleanReg = registeredItems != null
        ? _cleanItemIds(registeredItems)
        : this.registeredItems;
    return DayCheckinRecord(
      leaveSeats: cleanLeave,
      missingByItem: cleanMissing,
      registeredItems: cleanReg,
    );
  }

  Map<String, dynamic> toJson() {
    final missingJson = <String, List<int>>{};
    final keys = missingByItem.keys.toList()..sort();
    for (final k in keys) {
      final list = _cleanSeatList(missingByItem[k] ?? const <int>[]);
      if (list.isNotEmpty) {
        missingJson[k] = list;
      }
    }
    final reg = _cleanItemIds(registeredItems);
    return <String, dynamic>{
      'leaveSeats': _cleanSeatList(leaveSeats),
      'missing': missingJson,
      if (reg.isNotEmpty) 'registered': reg,
    };
  }

  factory DayCheckinRecord.fromJson(dynamic raw) {
    if (raw is! Map) return const DayCheckinRecord();
    final leave = _parseSeatList(raw['leaveSeats']);
    final missing = <String, List<int>>{};
    final rawMissing = raw['missing'];
    if (rawMissing is Map) {
      for (final e in rawMissing.entries) {
        final itemId = e.key.toString().trim();
        if (itemId.isEmpty || itemId.length > 128) continue;
        final seats = _parseSeatList(e.value);
        if (seats.isNotEmpty) {
          missing[itemId] = seats;
        }
      }
    }
    final rawReg = raw['registered'];
    final reg = rawReg is List
        ? _cleanItemIds(rawReg.map((e) => e.toString()))
        : const <String>[];
    return DayCheckinRecord(
      leaveSeats: leave,
      missingByItem: missing,
      registeredItems: reg,
    );
  }
}

/// Complete check-in state stored in `data.json` and synced to server/mobile.
class CheckinData {
  const CheckinData({
    this.seatConfig = const ClassSeatConfig(),
    this.days = const <String, DayCheckinRecord>{},
  });

  final ClassSeatConfig seatConfig;
  final Map<String, DayCheckinRecord> days;

  bool get isDefaultEmpty => seatConfig.isDefault && days.isEmpty;

  DayCheckinRecord recordFor(String dateKey) =>
      days[dateKey] ?? const DayCheckinRecord();

  /// Active leave seats for [dateKey] (filtered against current seat bounds & excluded seats).
  List<int> effectiveLeaveSeats(String dateKey) {
    final excluded = seatConfig.excludedSet;
    return <int>[
      for (final s in recordFor(dateKey).leaveSeats.toSet())
        if (s >= 1 && s <= seatConfig.seatCount && !excluded.contains(s)) s,
    ];
  }

  /// Active unexcused missing seats for [itemId] on [dateKey]
  /// (excludes excluded seats and students marked on leave for that date).
  List<int> effectiveMissingSeats(String dateKey, String itemId) {
    final excluded = seatConfig.excludedSet;
    final leave = recordFor(dateKey).leaveSeats.toSet();
    return <int>[
      for (final s in recordFor(dateKey).missingFor(itemId).toSet())
        if (s >= 1 &&
            s <= seatConfig.seatCount &&
            !excluded.contains(s) &&
            !leave.contains(s))
          s,
    ];
  }

  CheckinData copyWith({
    ClassSeatConfig? seatConfig,
    Map<String, DayCheckinRecord>? days,
  }) {
    return CheckinData(
      seatConfig: seatConfig ?? this.seatConfig,
      days: days ?? this.days,
    );
  }

  CheckinData withDayRecord(String dateKey, DayCheckinRecord record) {
    final nextDays = Map<String, DayCheckinRecord>.from(days);
    if (record.isEmpty) {
      nextDays.remove(dateKey);
    } else {
      nextDays[dateKey] = record;
    }
    return copyWith(days: nextDays);
  }

  CheckinData toggleLeave(String dateKey, int seat) {
    if (seat < 1 || seat > seatConfig.seatCount) return this;
    final rec = recordFor(dateKey);
    final nextLeave = rec.leaveSeats.toSet();
    if (!nextLeave.remove(seat)) {
      nextLeave.add(seat);
    }
    return withDayRecord(
      dateKey,
      rec.copyWith(leaveSeats: _cleanSeatList(nextLeave)),
    );
  }

  bool isItemRegistered(String dateKey, String itemId) =>
      recordFor(dateKey).isItemRegistered(itemId);

  CheckinData registerItem(String dateKey, String itemId) {
    final id = itemId.trim();
    if (id.isEmpty) return this;
    final rec = recordFor(dateKey);
    if (rec.registeredItems.contains(id)) return this;
    return withDayRecord(
      dateKey,
      rec.copyWith(registeredItems: <String>[...rec.registeredItems, id]),
    );
  }

  CheckinData unregisterItem(String dateKey, String itemId) {
    final id = itemId.trim();
    if (id.isEmpty) return this;
    final rec = recordFor(dateKey);
    final nextReg = rec.registeredItems.where((e) => e != id).toList();
    final nextMap = Map<String, List<int>>.from(rec.missingByItem)..remove(id);
    return withDayRecord(
      dateKey,
      rec.copyWith(missingByItem: nextMap, registeredItems: nextReg),
    );
  }

  CheckinData toggleMissing(String dateKey, String itemId, int seat) {
    if (seat < 1 || seat > seatConfig.seatCount || itemId.trim().isEmpty) {
      return this;
    }
    final rec = recordFor(dateKey);
    final nextMap = Map<String, List<int>>.from(rec.missingByItem);
    final current = (nextMap[itemId] ?? const <int>[]).toSet();
    final added = !current.remove(seat);
    if (added) {
      current.add(seat);
    }
    if (current.isEmpty) {
      nextMap.remove(itemId);
    } else {
      nextMap[itemId] = _cleanSeatList(current);
    }
    final nextReg = (added || rec.isItemRegistered(itemId))
        ? <String>[...rec.registeredItems, itemId]
        : rec.registeredItems;
    return withDayRecord(
      dateKey,
      rec.copyWith(missingByItem: nextMap, registeredItems: nextReg),
    );
  }

  CheckinData clearItemMissing(String dateKey, String itemId) {
    final id = itemId.trim();
    if (id.isEmpty) return this;
    final rec = recordFor(dateKey);
    final nextMap = Map<String, List<int>>.from(rec.missingByItem)..remove(id);
    final nextReg = <String>[...rec.registeredItems, id];
    return withDayRecord(
      dateKey,
      rec.copyWith(missingByItem: nextMap, registeredItems: nextReg),
    );
  }

  /// Additive merge used by JSON backup import.
  CheckinData mergeImported(CheckinData incoming) {
    final nextConfig = seatConfig.isDefault ? incoming.seatConfig : seatConfig;
    final mergedDays = Map<String, DayCheckinRecord>.from(days);
    for (final entry in incoming.days.entries) {
      final existing = mergedDays[entry.key];
      if (existing == null) {
        mergedDays[entry.key] = entry.value;
      } else {
        final mergedLeave = _cleanSeatList([
          ...existing.leaveSeats,
          ...entry.value.leaveSeats,
        ]);
        final mergedMissing = <String, List<int>>{
          for (final m in existing.missingByItem.entries)
            m.key: List<int>.from(m.value),
        };
        for (final m in entry.value.missingByItem.entries) {
          final combined = _cleanSeatList([
            ...(mergedMissing[m.key] ?? const <int>[]),
            ...m.value,
          ]);
          if (combined.isNotEmpty) {
            mergedMissing[m.key] = combined;
          }
        }
        mergedDays[entry.key] = DayCheckinRecord(
          leaveSeats: mergedLeave,
          missingByItem: mergedMissing,
          registeredItems: _cleanItemIds(<String>[
            ...existing.registeredItems,
            ...entry.value.registeredItems,
          ]),
        );
      }
    }
    return CheckinData(seatConfig: nextConfig, days: mergedDays);
  }

  Map<String, dynamic> toJson() {
    final daysJson = <String, dynamic>{};
    final sortedDates = days.keys.toList()..sort();
    for (final dk in sortedDates) {
      final rec = days[dk]!;
      if (!rec.isEmpty) {
        daysJson[dk] = rec.toJson();
      }
    }
    return <String, dynamic>{
      'seatCount': seatConfig.seatCount,
      'excludedSeats': seatConfig.excludedSeats,
      'days': daysJson,
    };
  }

  factory CheckinData.fromJson(dynamic raw) {
    if (raw is! Map) return const CheckinData();
    final seatConfig = ClassSeatConfig.fromJson(raw);
    final days = <String, DayCheckinRecord>{};
    final rawDays = raw['days'];
    if (rawDays is Map) {
      for (final e in rawDays.entries) {
        final dk = e.key.toString();
        if (!ZuoyetieDateUtils.isValidDateKey(dk)) continue;
        final rec = DayCheckinRecord.fromJson(e.value);
        if (!rec.isEmpty) {
          days[dk] = rec;
        }
      }
    }
    return CheckinData(seatConfig: seatConfig, days: days);
  }
}

List<int> _parseSeatList(
  dynamic raw, {
  int maxSeat = ClassSeatConfig.maxSeatCount,
}) {
  if (raw is! List) return const <int>[];
  final set = <int>{};
  for (final v in raw) {
    final n = v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
    if (n != null && n >= ClassSeatConfig.minSeatCount && n <= maxSeat) {
      set.add(n);
    }
  }
  final out = set.toList()..sort();
  return List<int>.unmodifiable(out);
}

List<int> _cleanSeatList(
  Iterable<int> seats, {
  int maxSeat = ClassSeatConfig.maxSeatCount,
}) {
  final set = <int>{
    for (final n in seats)
      if (n >= ClassSeatConfig.minSeatCount && n <= maxSeat) n,
  };
  final out = set.toList()..sort();
  return List<int>.unmodifiable(out);
}

List<String> _cleanItemIds(Iterable<String> ids) {
  final set = <String>{
    for (final raw in ids)
      if (raw.trim().isNotEmpty && raw.trim().length <= 128) raw.trim(),
  };
  final out = set.toList()..sort();
  return List<String>.unmodifiable(out);
}
