#include "infrastructure/ai/OnnxSentimentEngine.h"
#include <cmath>
#include <iostream>

int main(int argc, char **argv) {
  if (argc != 3) {
    std::cerr << "usage: onnx_smoke MODEL VOCAB\n";
    return 1;
  }
  heartlake::ai::OnnxSentimentEngine engine;
  if (!engine.initialize(argv[1], argv[2], 1)) return 2;

  const auto positive = engine.analyze("今天真开心，我很喜欢这里！");
  const auto negative = engine.analyze("我很难过，今天太糟糕了。");
  for (const auto &result : {positive, negative}) {
    if (!std::isfinite(result.score) || std::abs(result.score) > 1 ||
        !std::isfinite(result.confidence) || result.confidence < 0 ||
        result.confidence > 1) return 3;
  }
  std::cout << "positive=" << positive.score << " negative=" << negative.score << '\n';
  return positive.score > 0 && negative.score < 0 ? 0 : 4;
}
