#pragma once

#include <json/json.h>

namespace heartlake::application {

struct EdgeAIConfigUpdate {
  Json::Value persisted;
  Json::Value runtime;
  Json::Value applied{Json::arrayValue};
  Json::Value restartRequired{Json::arrayValue};
  Json::Value ignored{Json::arrayValue};
};

// 只解析和验证配置。调用方负责持久化和重载引擎。
EdgeAIConfigUpdate parseEdgeAIConfigUpdate(const Json::Value &body,
                                           Json::Value current);
Json::Value buildAdminEdgeAIConfigPayload(const Json::Value &aiConfig,
                                          const Json::Value &engineStats,
                                          bool engineEnabled);
} // namespace heartlake::application
