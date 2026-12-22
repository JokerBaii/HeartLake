#pragma once
#include <json/json.h>
#include <string>

namespace heartlake::utils {
inline void setMirroredConfig(Json::Value &config, const std::string &snakeKey,
                              const std::string &camelKey,
                              const Json::Value &value) {
  config[snakeKey] = value;
  config[camelKey] = value;
}

} // namespace heartlake::utils
