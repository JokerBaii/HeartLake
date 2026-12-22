#include "application/EdgeAIConfig.h"
#include "utils/Pagination.h"
#include "utils/StringUtils.h"
#include <stdexcept>

using heartlake::application::parseEdgeAIConfigUpdate;

int main() {
  static_assert(heartlake::utils::paginationOffset(100000, 100000) == 9999900000LL);
  if (heartlake::utils::trimAscii("  心湖\n") != "心湖") return 1;
  Json::Value body, current;
  current["model_path"] = "unchanged";
  body["edgeAIEnabled"] = "on";
  body["cacheTTL"] = "60";
  body["onnxThreads"] = 3;
  body["unknown"] = 7;
  const auto update = parseEdgeAIConfigUpdate(body, current);
  if (!update.runtime["enabled"].asBool() ||
      update.runtime["sentiment_cache_ttl"].asInt() != 60 ||
      update.runtime.isMember("onnx_threads") ||
      update.persisted["model_path"] != "unchanged" ||
      update.persisted["onnx_threads"].asInt() != 3 ||
      update.persisted.isMember("unknown") ||
      update.applied.size() != 2 || update.restartRequired.size() != 1 ||
      update.ignored.size() != 1) return 2;
  for (const char *key : {"dp_epsilon", "onnxThreads", "enabled"}) {
    Json::Value bad;
    bad[key] = "NaN";
    try {
      parseEdgeAIConfigUpdate(bad, current);
      return 3;
    } catch (const std::invalid_argument &) {
      // 无效值应在持久化前被拒绝。
    }
  }
}
