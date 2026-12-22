#include "application/EdgeAIConfig.h"
#include "utils/EnvUtils.h"
#include "utils/JsonFields.h"
#include "utils/StringUtils.h"
#include <cmath>
#include <stdexcept>
#include <utility>

namespace heartlake::application {
namespace {
using utils::trimAscii;
bool parseJsonBoolValue(const Json::Value &value, bool fallback) {
  if (value.isBool()) {
    return value.asBool();
  }
  if (value.isIntegral()) {
    return value.asInt() != 0;
  }
  if (value.isString()) {
    return heartlake::utils::parseBoolEnv(value.asCString(), fallback);
  }
  return fallback;
}

bool requireJsonBoolValue(const Json::Value &value,
                          const std::string &fieldName) {
  if (value.isBool()) {
    return value.asBool();
  }
  if (value.isIntegral()) {
    return value.asInt() != 0;
  }
  if (value.isString()) {
    auto normalized = trimAscii(value.asString());
    std::transform(
        normalized.begin(), normalized.end(), normalized.begin(),
        [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
    if (normalized == "1" || normalized == "true" || normalized == "on") {
      return true;
    }
    if (normalized == "0" || normalized == "false" || normalized == "off") {
      return false;
    }
  }
  throw std::invalid_argument(fieldName + " 必须为布尔值");
}

int requireJsonIntValue(const Json::Value &value,
                        const std::string &fieldName) {
  if (value.isInt()) {
    return value.asInt();
  }
  if (value.isString()) {
    try {
      const auto normalized = trimAscii(value.asString());
      size_t parsedLength = 0;
      const int parsed = std::stoi(normalized, &parsedLength);
      if (parsedLength == normalized.size()) {
        return parsed;
      }
    } catch (const std::exception &e) {
      throw std::invalid_argument(fieldName + " 必须为整数: " + e.what());
    }
  }
  throw std::invalid_argument(fieldName + " 必须为整数");
}

double requireJsonDoubleValue(const Json::Value &value,
                              const std::string &fieldName) {
  if (value.isDouble() || value.isInt() || value.isUInt()) {
    return value.asDouble();
  }
  if (value.isString()) {
    try {
      const auto normalized = trimAscii(value.asString());
      size_t parsedLength = 0;
      const double parsed = std::stod(normalized, &parsedLength);
      if (parsedLength == normalized.size() && std::isfinite(parsed)) {
        return parsed;
      }
    } catch (const std::exception &e) {
      throw std::invalid_argument(fieldName + " 必须为数字: " + e.what());
    }
  }
  throw std::invalid_argument(fieldName + " 必须为数字");
}

std::string parseJsonStringValue(const Json::Value &value,
                                 const std::string &fallback = "") {
  if (value.isString()) {
    const auto normalized = trimAscii(value.asString());
    return normalized.empty() ? fallback : normalized;
  }
  if (value.isBool()) {
    return value.asBool() ? "true" : "false";
  }
  return fallback;
}

} // namespace

EdgeAIConfigUpdate parseEdgeAIConfigUpdate(const Json::Value &body,
                                           Json::Value current) {
  if (!body.isObject())
    throw std::invalid_argument("配置必须为 JSON 对象");
  EdgeAIConfigUpdate update;
  update.persisted = std::move(current);
  for (const auto &key : body.getMemberNames()) {
    const auto &value = body[key];
    const auto apply = [&](const char *name, const Json::Value &parsed,
                           const char *runtimeName = nullptr) {
      update.persisted[name] = parsed;
      update.runtime[runtimeName ? runtimeName : name] = parsed;
      update.applied.append(key);
    };

    if (key == "enabled" || key == "edge_ai_enabled" ||
        key == "edgeAIEnabled") {
      const bool enabled = requireJsonBoolValue(value, key);
      apply("edge_ai_enabled", enabled, "enabled");
    } else if (key == "hnsw_m" || key == "hnswM") {
      const int parsed = requireJsonIntValue(value, key);
      apply("hnsw_m", parsed);
    } else if (key == "hnsw_ef_construction" || key == "hnswEfConstruction") {
      const int parsed = requireJsonIntValue(value, key);
      apply("hnsw_ef_construction", parsed);
    } else if (key == "hnsw_ef_search" || key == "hnswEfSearch") {
      const int parsed = requireJsonIntValue(value, key);
      apply("hnsw_ef_search", parsed);
    } else if (key == "dp_epsilon" || key == "dpEpsilon" ||
               key == "maxEpsilon" || key == "privacyEpsilon" ||
               key == "max_epsilon" || key == "privacy_epsilon") {
      const double parsed = requireJsonDoubleValue(value, key);
      apply("dp_epsilon", parsed);
    } else if (key == "dp_delta" || key == "dpDelta") {
      const double parsed = requireJsonDoubleValue(value, key);
      apply("dp_delta", parsed);
    } else if (key == "pulse_window_seconds" || key == "pulseWindowSeconds") {
      const int parsed = requireJsonIntValue(value, key);
      apply("pulse_window_seconds", parsed);
    } else if (key == "cacheTTL" || key == "cache_ttl" ||
               key == "sentiment_cache_ttl") {
      const int parsed = requireJsonIntValue(value, key);
      apply("sentiment_cache_ttl", parsed);
    } else if (key == "sentimentCacheMax" || key == "sentiment_cache_max") {
      const int parsed = std::max(1, requireJsonIntValue(value, key));
      apply("sentiment_cache_max", parsed);
    } else if (key == "onnx_enabled" || key == "onnxEnabled") {
      update.persisted["onnx_enabled"] = parseJsonStringValue(value, "auto");
      update.restartRequired.append(key);
    } else if (key == "inferenceEngine") {
      const auto engineName = parseJsonStringValue(value, "onnx");
      update.persisted["onnx_enabled"] =
          engineName == "onnx" ? "true" : "false";
      update.restartRequired.append(key);
    } else if (key == "model_path" || key == "modelPath") {
      update.persisted["model_path"] = parseJsonStringValue(value);
      update.restartRequired.append(key);
    } else if (key == "vocab_path" || key == "vocabPath") {
      update.persisted["vocab_path"] = parseJsonStringValue(value);
      update.restartRequired.append(key);
    } else if (key == "onnx_threads" || key == "onnxThreads") {
      update.persisted["onnx_threads"] = requireJsonIntValue(value, key);
      update.restartRequired.append(key);
    } else if (key == "cacheStrategy" || key == "cache_strategy" ||
               key == "maxBatchSize" || key == "max_batch_size" ||
               key == "cacheSizeMB" || key == "cache_size_mb" ||
               key == "federatedInterval" || key == "federated_interval" ||
               key == "emotionModel" || key == "emotion_model" ||
               key == "vectorSearchEnabled" || key == "vector_search_enabled" ||
               key == "inferenceTimeout" || key == "inference_timeout" ||
               key == "cacheEnabled" || key == "cache_enabled" ||
               key == "federatedEnabled" || key == "federated_enabled" ||
               key == "quantization_bits") {
      update.persisted[key] = value;
      update.restartRequired.append(key);
    } else {
      update.ignored.append(key);
    }
  }

  return update;
}

Json::Value buildAdminEdgeAIConfigPayload(const Json::Value &aiConfig,
                                          const Json::Value &engineStats,
                                          bool engineEnabled) {
  const bool edgeAiEnabled =
      aiConfig.isMember("edge_ai_enabled")
          ? parseJsonBoolValue(aiConfig["edge_ai_enabled"],
                               heartlake::utils::parseBoolEnv(
                                   std::getenv("EDGE_AI_ENABLED"), true))
          : heartlake::utils::parseBoolEnv(std::getenv("EDGE_AI_ENABLED"),
                                           true);
  const std::string onnxEnabled =
      aiConfig.isMember("onnx_enabled")
          ? parseJsonStringValue(aiConfig["onnx_enabled"], "auto")
          : parseJsonStringValue(
                Json::Value(std::getenv("EDGE_AI_ONNX_ENABLED")
                                ? std::getenv("EDGE_AI_ONNX_ENABLED")
                                : "auto"),
                "auto");

  Json::Value config;
  utils::setMirroredConfig(config, "edge_ai_enabled", "edgeAIEnabled",
                           edgeAiEnabled);
  config["enabled"] = edgeAiEnabled;
  utils::setMirroredConfig(config, "onnx_enabled", "onnxEnabled", onnxEnabled);
  config["inferenceEngine"] = onnxEnabled == "false" ? "builtin" : "onnx";
  utils::setMirroredConfig(
      config, "model_path", "modelPath",
      aiConfig.get("model_path", std::getenv("EDGE_AI_MODEL_PATH")
                                     ? std::getenv("EDGE_AI_MODEL_PATH")
                                     : "./models/sentiment_zh.onnx"));
  utils::setMirroredConfig(
      config, "vocab_path", "vocabPath",
      aiConfig.get("vocab_path", std::getenv("EDGE_AI_VOCAB_PATH")
                                     ? std::getenv("EDGE_AI_VOCAB_PATH")
                                     : ""));
  utils::setMirroredConfig(config, "onnx_threads", "onnxThreads",
                           aiConfig.get("onnx_threads", 2));
  utils::setMirroredConfig(
      config, "hnsw_m", "hnswM",
      aiConfig.get("hnsw_m", engineStats.get("hnsw_m", 16)));
  utils::setMirroredConfig(
      config, "hnsw_ef_construction", "hnswEfConstruction",
      aiConfig.get("hnsw_ef_construction",
                   engineStats.get("hnsw_ef_construction", 200)));
  utils::setMirroredConfig(
      config, "hnsw_ef_search", "hnswEfSearch",
      aiConfig.get("hnsw_ef_search", engineStats.get("hnsw_ef_search", 50)));
  utils::setMirroredConfig(
      config, "dp_epsilon", "dpEpsilon",
      aiConfig.get("dp_epsilon", engineStats.get("dp_epsilon", 1.0)));
  utils::setMirroredConfig(
      config, "dp_delta", "dpDelta",
      aiConfig.get("dp_delta", engineStats.get("dp_delta", 1e-5)));
  utils::setMirroredConfig(
      config, "pulse_window_seconds", "pulseWindowSeconds",
      aiConfig.get("pulse_window_seconds",
                   engineStats.get("pulse_window_seconds", 300)));
  utils::setMirroredConfig(
      config, "sentiment_cache_ttl", "cacheTTL",
      aiConfig.get("sentiment_cache_ttl",
                   engineStats.get("sentiment_cache_ttl_seconds", 300)));
  utils::setMirroredConfig(
      config, "sentiment_cache_max", "sentimentCacheMax",
      aiConfig.get(
          "sentiment_cache_max",
          engineStats.get("sentiment_cache_max_entries", Json::UInt64(4096))));
  config["privacyEpsilon"] = config["dp_epsilon"];
  config["maxEpsilon"] = config["dp_epsilon"];
  utils::setMirroredConfig(
      config, "cache_strategy", "cacheStrategy",
      aiConfig.get("cacheStrategy", aiConfig.get("cache_strategy", "lru")));
  utils::setMirroredConfig(
      config, "max_batch_size", "maxBatchSize",
      aiConfig.get("maxBatchSize", aiConfig.get("max_batch_size", 32)));
  utils::setMirroredConfig(
      config, "cache_size_mb", "cacheSizeMB",
      aiConfig.get("cacheSizeMB", aiConfig.get("cache_size_mb", 256)));
  utils::setMirroredConfig(
      config, "federated_interval", "federatedInterval",
      aiConfig.get("federatedInterval",
                   aiConfig.get("federated_interval", 300)));
  utils::setMirroredConfig(
      config, "emotion_model", "emotionModel",
      aiConfig.get("emotionModel", aiConfig.get("emotion_model", "standard")));
  utils::setMirroredConfig(
      config, "vector_search_enabled", "vectorSearchEnabled",
      aiConfig.get("vectorSearchEnabled",
                   aiConfig.get("vector_search_enabled", edgeAiEnabled)));
  utils::setMirroredConfig(
      config, "cache_enabled", "cacheEnabled",
      aiConfig.get("cacheEnabled", aiConfig.get("cache_enabled", true)));
  utils::setMirroredConfig(
      config, "federated_enabled", "federatedEnabled",
      aiConfig.get("federatedEnabled",
                   aiConfig.get("federated_enabled", edgeAiEnabled)));
  utils::setMirroredConfig(
      config, "inference_timeout", "inferenceTimeout",
      aiConfig.get("inferenceTimeout",
                   aiConfig.get("inference_timeout", 5000)));
  config["quantization_bits"] = aiConfig.get("quantization_bits", 8);
  config["engine_enabled"] = engineEnabled;
  return config;
}

} // namespace heartlake::application
