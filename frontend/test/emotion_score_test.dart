import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/utils/emotion_score.dart';

import 'package:heart_lake/utils/mood_colors.dart';

void main() {
  test('已标注情绪优先，空记录保留空状态', () {
    expect(MoodColors.resolve('sad', 1), MoodType.sad);
    expect(MoodColors.resolve(null, 1), MoodColors.fromSentimentScore(1));
    expect(MoodColors.resolve(null, null), isNull);
  });

  test('优先使用原量表，分数缺失不视为中性', () {
    final day = {'score': 0.8, 'raw_score': -0.5};
    expect(normalizedDayScore(day), 0.8);
    expect(daySentimentScore(day), -0.5);
    expect(normalizedDayScore({}), isNull);
    expect(daySentimentScore({}), isNull);
  });

  test('分数在两种量表间转换时限制范围', () {
    expect(normalizedDayScore({'raw_score': -0.5}), 0.25);
    expect(normalizedDayScore({'raw_score': 2}), 1);
    expect(daySentimentScore({'score': 0.25}), -0.5);
    expect(daySentimentScore({'score': -1}), -1);
  });
}
