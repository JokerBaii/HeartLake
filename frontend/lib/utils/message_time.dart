/// 接受 PostgreSQL 时间文本和 Unix 秒/毫秒。缺失或异常时间不伪造为当前时间。
DateTime? parseMessageTime(Object? value) {
  final text = value?.toString().trim() ?? '';
  if (text.isEmpty) return null;
  final n = num.tryParse(text);
  DateTime? time;
  if (n != null) {
    if (!n.isFinite || n < 946684800 || n >= 4102444800000) return null;
    final millis = n < 10000000000 ? n * 1000 : n;
    time = DateTime.fromMillisecondsSinceEpoch(millis.toInt(), isUtc: true);
  } else {
    time = DateTime.tryParse(text);
  }
  if (time == null ||
      time.toUtc().year < 2000 ||
      time.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
    return null;
  }
  return time.toLocal();
}
