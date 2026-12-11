class BettingReportDateRange {
  const BettingReportDateRange({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  static BettingReportDateRange today() {
    final shanghai = DateTime.now().toUtc().add(const Duration(hours: 8));
    final shanghaiCivil = DateTime.utc(
      shanghai.year,
      shanghai.month,
      shanghai.day,
      shanghai.hour,
      shanghai.minute,
      shanghai.second,
    );
    final hasReachedCutoff =
        shanghaiCivil.hour > 12 ||
        (shanghaiCivil.hour == 12 && shanghaiCivil.minute >= 0);
    final baseDay = hasReachedCutoff
        ? shanghaiCivil
        : shanghaiCivil.subtract(const Duration(days: 1));
    final start = DateTime.utc(baseDay.year, baseDay.month, baseDay.day, 12);
    return BettingReportDateRange(
      start: start,
      end: start.add(const Duration(days: 1)),
    );
  }

  static String format(DateTime value) {
    final y = value.year.toString().padLeft(4, '0');
    final m = value.month.toString().padLeft(2, '0');
    final d = value.day.toString().padLeft(2, '0');
    final hh = value.hour.toString().padLeft(2, '0');
    final mm = value.minute.toString().padLeft(2, '0');
    final ss = value.second.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm:$ss';
  }
}
