class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.name,
    required this.startTime,
    required this.durationMinutes,
    required this.location,
    this.notes,
  });

  final String id;
  final String name;
  final DateTime startTime;
  final int durationMinutes;
  final String location;
  final String? notes;

  DateTime get endTime => startTime.add(Duration(minutes: durationMinutes));

  bool isActiveAt(DateTime time) {
    return (time.isAtSameMomentAs(startTime) || time.isAfter(startTime)) &&
        time.isBefore(endTime);
  }

  bool isEndingSoon(DateTime time) {
    if (!isActiveAt(time)) return false;
    final end = endTime;
    return time.isAfter(end.subtract(const Duration(minutes: 15)));
  }
}
