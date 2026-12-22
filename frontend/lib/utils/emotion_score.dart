/// 日历和热力图的亮度使用 [0, 1]，情绪分析使用 [-1, 1]。
/// 两个字段都存在时优先读取目标量表，缺失时才换算。
double? normalizedDayScore(Map<String, dynamic> day) {
  final score = day['score'];
  if (score is num) return score.toDouble().clamp(0.0, 1.0);
  final raw = day['raw_score'];
  return raw is num ? (raw.toDouble().clamp(-1.0, 1.0) + 1) / 2 : null;
}

double? daySentimentScore(Map<String, dynamic> day) {
  final raw = day['raw_score'];
  if (raw is num) return raw.toDouble().clamp(-1.0, 1.0);
  final score = normalizedDayScore(day);
  return score == null ? null : score * 2 - 1;
}
