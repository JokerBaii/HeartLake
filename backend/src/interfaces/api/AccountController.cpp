#include "utils/StringUtils.h"
#include "utils/UserSession.h"
#include "infrastructure/realtime/WebSocketHub.h"
#include "utils/Pagination.h"
#include "interfaces/api/AccountController.h"
#include "infrastructure/cache/CacheManager.h"
#include "infrastructure/di/ServiceLocator.h"
#include "infrastructure/services/DataExportService.h"
#include "utils/IdGenerator.h"
#include "utils/RequestHelper.h"
#include "utils/ResponseUtil.h"
#include "utils/SecurityLogger.h"
#include "utils/Validator.h"
#include <drogon/drogon.h>
#include <openssl/sha.h>
#include <algorithm>
#include <cctype>
#include <iomanip>
#include <sstream>
#include <stdexcept>
#include <thread>

using namespace heartlake::controllers;
using namespace heartlake::utils;

namespace {
std::string normalizeNickname(const std::string &raw) {
  return Validator::sanitizeHtml(heartlake::utils::trimAscii(raw));
}

std::string normalizeUpperToken(const std::string &raw) {
  auto token = heartlake::utils::trimAscii(raw);
  std::transform(token.begin(), token.end(), token.begin(),
                 [](unsigned char c) {
                   return static_cast<char>(std::toupper(c));
                 });
  return token;
}

bool hasCompatibleConfirmation(const Json::Value *json,
                               std::initializer_list<const char *> accepted,
                               bool allowMissing = false) {
  if (json == nullptr || !json->isMember("confirmation")) {
    return allowMissing;
  }
  if (!(*json)["confirmation"].isString()) {
    return false;
  }

  const auto confirmation = normalizeUpperToken((*json)["confirmation"].asString());
  return std::any_of(accepted.begin(), accepted.end(),
                     [&](const char *candidate) {
                       return confirmation == candidate;
                     });
}

bool requireBoolField(const Json::Value &json, const char *key) {
  if (!json.isMember(key)) {
    throw std::invalid_argument(std::string("缺少字段: ") + key);
  }
  const auto &v = json[key];
  if (v.isBool()) return v.asBool();
  if (v.isInt() || v.isUInt()) return v.asInt() != 0;
  if (v.isString()) {
    auto s = heartlake::utils::trimAscii(v.asString());
    std::transform(s.begin(), s.end(), s.begin(), [](unsigned char c) {
      return static_cast<char>(std::tolower(c));
    });
    if (s == "true" || s == "1" || s == "yes" || s == "on") return true;
    if (s == "false" || s == "0" || s == "no" || s == "off") return false;
  }
  throw std::invalid_argument(std::string("字段格式错误: ") + key);
}

std::string requireVisibilityField(const Json::Value &json) {
  if (!json.isMember("profile_visibility")) {
    throw std::invalid_argument("缺少字段: profile_visibility");
  }

  std::string visibility;
  const auto &value = json["profile_visibility"];
  if (value.isString()) {
    visibility = heartlake::utils::trimAscii(value.asString());
  } else if (value.isBool()) {
    visibility = value.asBool() ? "public" : "private";
  } else if (value.isInt() || value.isUInt()) {
    visibility = value.asInt() == 0 ? "private" : "public";
  } else {
    throw std::invalid_argument("字段格式错误: profile_visibility");
  }

  std::transform(visibility.begin(), visibility.end(), visibility.begin(),
                 [](unsigned char c) {
                   return static_cast<char>(std::tolower(c));
                 });
  if (visibility != "public" && visibility != "private" &&
      visibility != "friends") {
    throw std::invalid_argument("字段取值无效: profile_visibility");
  }
  return visibility;
}

std::string sha256HexAccount(const std::string &value) {
  unsigned char digest[SHA256_DIGEST_LENGTH];
  SHA256(reinterpret_cast<const unsigned char *>(value.data()), value.size(),
         digest);
  std::ostringstream oss;
  oss << std::hex << std::setfill('0');
  for (unsigned char byte : digest) {
    oss << std::setw(2) << static_cast<int>(byte);
  }
  return oss.str();
}

ValidationResult validateAvatarUrlOrMediaPath(const std::string &avatarUrl) {
  if (avatarUrl.empty()) {
    return ValidationResult::valid();
  }
  if (avatarUrl.rfind("/heartlake/api/media/", 0) == 0 ||
      avatarUrl.rfind("/api/media/", 0) == 0 ||
      avatarUrl.rfind("api/media/", 0) == 0 ||
      avatarUrl.rfind("/media/", 0) == 0 ||
      avatarUrl.rfind("media/", 0) == 0) {
    return Validator::checkPathTraversal(avatarUrl, "头像地址");
  }
  return Validator::url(avatarUrl, "头像地址");
}

void invalidateUserProfileCache(const std::string &userId) {
  try {
    auto cache = heartlake::core::di::ServiceLocator::instance()
                     .resolve<heartlake::core::cache::CacheManager>();
    if (cache) {
      cache->invalidate("user:" + userId);
      cache->invalidate("user:summary:" + userId);
    }
  } catch (const std::exception &) {
  }
}
} // namespace

// ==================== 个人信息管理 ====================

void AccountController::getAccountInfo(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    auto result =
        dbClient->execSqlSync("SELECT user_id, username, nickname, avatar_url, "
                              "bio, gender, birthday, location, email, "
                              "is_anonymous, status, created_at, "
                              "last_active_at "
                              "FROM users WHERE user_id = $1",
                              userId);

    if (result.empty()) {
      callback(ResponseUtil::notFound("用户不存在"));
      return;
    }

    auto row = *safeRow(result);
    Json::Value data;
    data["user_id"] = row["user_id"].as<std::string>();
    data["username"] =
        row["username"].isNull() ? "" : row["username"].as<std::string>();
    data["nickname"] =
        row["nickname"].isNull() ? "" : row["nickname"].as<std::string>();
    data["avatar_url"] =
        row["avatar_url"].isNull() ? "" : row["avatar_url"].as<std::string>();
    data["bio"] = row["bio"].isNull() ? "" : row["bio"].as<std::string>();
    data["gender"] =
        row["gender"].isNull() ? "" : row["gender"].as<std::string>();
    data["birthday"] =
        row["birthday"].isNull() ? "" : row["birthday"].as<std::string>();
    data["location"] =
        row["location"].isNull() ? "" : row["location"].as<std::string>();
    data["email"] = row["email"].isNull() ? "" : row["email"].as<std::string>();
    data["is_anonymous"] =
        row["is_anonymous"].isNull() ? true : row["is_anonymous"].as<bool>();
    data["status"] =
        row["status"].isNull() ? "active" : row["status"].as<std::string>();
    // BUG-FIX: created_at 可能为 NULL，添加空值保护
    data["created_at"] =
        row["created_at"].isNull() ? "" : row["created_at"].as<std::string>();
    data["last_active_at"] = row["last_active_at"].isNull()
                                 ? ""
                                 : row["last_active_at"].as<std::string>();

    callback(ResponseUtil::success(data));
  } catch (const std::exception &e) {
    LOG_ERROR << "getAccountInfo error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::updateAvatar(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("用户未认证"));
      return;
    }
    auto userId = *userIdOpt;
    auto json = req->getJsonObject();
    if (!json || (!json->isMember("avatar_url") && !json->isMember("avatar"))) {
      callback(ResponseUtil::badRequest("缺少avatar_url参数"));
      return;
    }

    const auto &avatarNode =
        json->isMember("avatar_url") ? (*json)["avatar_url"] : (*json)["avatar"];
    if (!avatarNode.isString()) {
      callback(ResponseUtil::badRequest("头像地址格式不正确"));
      return;
    }

    std::string avatarUrl = heartlake::utils::trimAscii(avatarNode.asString());
    if (!avatarUrl.empty()) {
      auto avatarValidation = validateAvatarUrlOrMediaPath(avatarUrl);
      if (!avatarValidation) {
        callback(ResponseUtil::badRequest(avatarValidation.errorMessage));
        return;
      }
    }
    auto dbClient = drogon::app().getDbClient("default");

    dbClient->execSqlSync(
        "UPDATE users SET avatar_url = NULLIF($1, ''), updated_at = NOW() "
        "WHERE user_id = $2",
        avatarUrl, userId);
    invalidateUserProfileCache(userId);

    Json::Value data;
    data["avatar_url"] = avatarUrl;
    callback(ResponseUtil::success(data, "头像更新成功"));
  } catch (const std::exception &e) {
    LOG_ERROR << "updateAvatar error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::updateProfile(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto json = req->getJsonObject();
    if (!json) {
      callback(ResponseUtil::badRequest("请求体必须是JSON格式"));
      return;
    }

    auto dbClient = drogon::app().getDbClient("default");
    std::vector<std::string> updates;
    std::vector<std::string> params;
    Json::Value updatedData(Json::objectValue);
    int paramIndex = 1;

    if (json->isMember("nickname")) {
      if (!(*json)["nickname"].isString()) {
        callback(ResponseUtil::badRequest("昵称格式不正确"));
        return;
      }
      std::string nickname = normalizeNickname((*json)["nickname"].asString());
      auto nicknameValidation = ValidationRules::nickname(nickname);
      if (!nicknameValidation) {
        callback(ResponseUtil::badRequest(nicknameValidation.errorMessage));
        return;
      }
      updates.push_back("nickname = $" + std::to_string(paramIndex++));
      params.push_back(nickname);
      updatedData["nickname"] = nickname;
    }
    if (json->isMember("bio")) {
      if (!(*json)["bio"].isString()) {
        callback(ResponseUtil::badRequest("个性签名格式不正确"));
        return;
      }
      std::string bio = Validator::sanitizeHtml((*json)["bio"].asString());
      auto bioValidation = Validator::length(bio, 0, 200, "个性签名");
      if (!bioValidation) {
        callback(ResponseUtil::badRequest(bioValidation.errorMessage));
        return;
      }
      updates.push_back("bio = $" + std::to_string(paramIndex++));
      params.push_back(bio);
      updatedData["bio"] = bio;
    }
    if (json->isMember("avatar_url") || json->isMember("avatar")) {
      const auto &avatarNode = json->isMember("avatar_url")
                                   ? (*json)["avatar_url"]
                                   : (*json)["avatar"];
      if (!avatarNode.isString()) {
        callback(ResponseUtil::badRequest("头像地址格式不正确"));
        return;
      }
      std::string avatarUrl = heartlake::utils::trimAscii(avatarNode.asString());
      if (!avatarUrl.empty()) {
        auto avatarValidation = validateAvatarUrlOrMediaPath(avatarUrl);
        if (!avatarValidation) {
          callback(ResponseUtil::badRequest(avatarValidation.errorMessage));
          return;
        }
      }
      updates.push_back("avatar_url = NULLIF($" + std::to_string(paramIndex++) +
                        ", '')");
      params.push_back(avatarUrl);
      updatedData["avatar_url"] = avatarUrl;
    }
    if (json->isMember("gender")) {
      if (!(*json)["gender"].isString()) {
        callback(ResponseUtil::badRequest("性别格式不正确"));
        return;
      }
      std::string gender = heartlake::utils::trimAscii((*json)["gender"].asString());
      auto genderValidation = Validator::length(gender, 0, 32, "性别");
      if (!genderValidation) {
        callback(ResponseUtil::badRequest(genderValidation.errorMessage));
        return;
      }
      updates.push_back("gender = NULLIF($" + std::to_string(paramIndex++) +
                        ", '')");
      params.push_back(gender);
      updatedData["gender"] = gender;
    }
    if (json->isMember("birthday")) {
      if (!(*json)["birthday"].isString()) {
        callback(ResponseUtil::badRequest("生日格式不正确"));
        return;
      }
      updates.push_back("birthday = NULLIF($" + std::to_string(paramIndex++) +
                        ", '')::date");
      const auto birthday = heartlake::utils::trimAscii((*json)["birthday"].asString());
      params.push_back(birthday);
      updatedData["birthday"] = birthday;
    }
    if (json->isMember("location")) {
      if (!(*json)["location"].isString()) {
        callback(ResponseUtil::badRequest("地区格式不正确"));
        return;
      }
      std::string location = heartlake::utils::trimAscii((*json)["location"].asString());
      auto locationValidation = Validator::length(location, 0, 128, "地区");
      if (!locationValidation) {
        callback(ResponseUtil::badRequest(locationValidation.errorMessage));
        return;
      }
      updates.push_back("location = NULLIF($" + std::to_string(paramIndex++) +
                        ", '')");
      params.push_back(location);
      updatedData["location"] = location;
    }
    if (json->isMember("email")) {
      if (!(*json)["email"].isString()) {
        callback(ResponseUtil::badRequest("邮箱格式不正确"));
        return;
      }
      std::string email = heartlake::utils::trimAscii((*json)["email"].asString());
      if (!email.empty()) {
        auto emailValidation = Validator::email(email);
        if (!emailValidation) {
          callback(ResponseUtil::badRequest(emailValidation.errorMessage));
          return;
        }
      }
      updates.push_back("email = NULLIF($" + std::to_string(paramIndex++) +
                        ", '')");
      params.push_back(email);
      updatedData["email"] = email;
    }
    if (json->isMember("is_anonymous")) {
      const auto &anonNode = (*json)["is_anonymous"];
      if (!anonNode.isBool()) {
        callback(ResponseUtil::badRequest("匿名身份开关格式不正确"));
        return;
      }
      const bool isAnon = anonNode.asBool();
      updates.push_back("is_anonymous = ($" + std::to_string(paramIndex++) +
                        " = 'true')");
      params.push_back(isAnon ? "true" : "false");
      updatedData["is_anonymous"] = isAnon;
    }

    if (updates.empty()) {
      callback(ResponseUtil::badRequest("没有要更新的字段"));
      return;
    }

    std::string sql = "UPDATE users SET " + updates[0];
    for (size_t i = 1; i < updates.size(); ++i) {
      sql += ", " + updates[i];
    }
    sql += " WHERE user_id = $" + std::to_string(paramIndex);

    // 动态执行SQL
    if (params.size() == 1) {
      dbClient->execSqlSync(sql, params[0], userId);
    } else if (params.size() == 2) {
      dbClient->execSqlSync(sql, params[0], params[1], userId);
    } else if (params.size() == 3) {
      dbClient->execSqlSync(sql, params[0], params[1], params[2], userId);
    } else if (params.size() == 4) {
      dbClient->execSqlSync(sql, params[0], params[1], params[2], params[3],
                            userId);
    } else if (params.size() == 5) {
      dbClient->execSqlSync(sql, params[0], params[1], params[2], params[3],
                            params[4], userId);
    } else if (params.size() == 6) {
      dbClient->execSqlSync(sql, params[0], params[1], params[2], params[3],
                            params[4], params[5], userId);
    } else if (params.size() == 7) {
      dbClient->execSqlSync(sql, params[0], params[1], params[2], params[3],
                            params[4], params[5], params[6], userId);
    } else if (params.size() == 8) {
      dbClient->execSqlSync(sql, params[0], params[1], params[2], params[3],
                            params[4], params[5], params[6], params[7], userId);
    }
    invalidateUserProfileCache(userId);

    callback(ResponseUtil::success(updatedData, "资料更新成功"));
  } catch (const std::exception &e) {
    LOG_ERROR << "updateProfile error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::getAccountStats(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免 attributes
    // 不存在时抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    Json::Value data;

    auto statsResult = dbClient->execSqlSync(
        "SELECT "
        "COALESCE(st.stone_count, 0) AS stone_count, "
        "COALESCE(fr.friend_count, 0) AS friend_count, "
        "COALESCE(rp.ripple_received, 0) AS ripple_received "
        "FROM users u "
        "LEFT JOIN LATERAL ("
        "  SELECT COUNT(*) FILTER (WHERE s.deleted_at IS NULL) AS stone_count "
        "  FROM stones s "
        "  WHERE s.user_id = u.user_id"
        ") st ON TRUE "
        "LEFT JOIN LATERAL ("
        "  SELECT COUNT(*) AS friend_count "
        "  FROM friends f "
        "  WHERE (f.user_id = u.user_id OR f.friend_id = u.user_id) "
        "    AND f.status = 'accepted'"
        ") fr ON TRUE "
        "LEFT JOIN LATERAL ("
        "  SELECT COUNT(*) AS ripple_received "
        "  FROM ripples r "
        "  JOIN stones s ON r.stone_id = s.stone_id "
        "  WHERE s.user_id = u.user_id AND s.deleted_at IS NULL"
        ") rp ON TRUE "
        "WHERE u.user_id = $1",
        userId);
    data["stone_count"] = statsResult[0]["stone_count"].as<int>();
    data["friend_count"] = statsResult[0]["friend_count"].as<int>();
    data["ripple_received"] = statsResult[0]["ripple_received"].as<int>();

    callback(ResponseUtil::success(data));
  } catch (const std::exception &e) {
    LOG_ERROR << "getAccountStats error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

// ==================== 账号安全 ====================

void AccountController::bindDevice(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    const auto userId = *userIdOpt;
    auto json = req->getJsonObject();
    if (!json || !(*json)["device_id"].isString() ||
        !(*json)["device_secret"].isString()) {
      callback(ResponseUtil::badRequest("缺少设备凭证参数"));
      return;
    }
    const auto deviceId = heartlake::utils::trimAscii((*json)["device_id"].asString());
    const auto deviceSecret =
        heartlake::utils::trimAscii((*json)["device_secret"].asString());
    if (deviceId.empty() || deviceId.size() > 128 ||
        deviceId.find_first_not_of(
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-") !=
            std::string::npos ||
        deviceSecret.size() != 64 ||
        deviceSecret.find_first_not_of("0123456789abcdef") != std::string::npos) {
      callback(ResponseUtil::badRequest("设备凭证格式不正确"));
      return;
    }
    const bool force = (*json).get("force", false).asBool();
    const auto secretHash = sha256HexAccount(deviceSecret);

    auto dbClient = drogon::app().getDbClient("default");
    auto tx = dbClient->newTransaction();
    tx->execSqlSync("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))",
                    deviceId);

    // 检查该硬件设备是否已绑定到其他账号
    auto existing = tx->execSqlSync(
        "SELECT user_id FROM users WHERE device_id = $1 AND user_id <> $2 LIMIT 1",
        deviceId, userId);
    if (!existing.empty()) {
      const auto otherUserId = existing[0]["user_id"].as<std::string>();
      if (!force) {
        callback(ResponseUtil::conflict("当前设备已绑定其他心湖账号，确认换绑后将绑定至当前账号"));
        return;
      }
      // 换绑时解绑旧账号的该硬件标识（旧账号仍可通过恢复密钥找回）
      tx->execSqlSync(
          "UPDATE users SET device_id = 'unbound_' || user_id, updated_at = NOW() "
          "WHERE user_id = $1",
          otherUserId);
    }

    tx->execSqlSync(
        "UPDATE users SET device_id = $1, device_secret_hash = $2, updated_at = NOW() "
        "WHERE user_id = $3",
        deviceId, secretHash, userId);

    Json::Value data;
    data["bound"] = true;
    data["device_id"] = deviceId;
    callback(ResponseUtil::success(data, "当前设备已绑定，卸载重装后可直接登录"));
  } catch (const std::exception &e) {
    LOG_ERROR << "bindDevice error: " << e.what();
    callback(ResponseUtil::internalError("绑定设备失败，请稍后重试"));
  }
}

void AccountController::getLoginDevices(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");
    const auto [page, pageSize] = safePagination(req);
    const int64_t offset = static_cast<int64_t>(page - 1) * pageSize;

    auto result = dbClient->execSqlSync(
        "SELECT session_id, device_type, device_name, ip_address, "
        "last_active_at, created_at, COUNT(*) OVER() AS total_count "
        "FROM user_sessions WHERE user_id = $1 AND is_active = true AND refresh_expires_at > NOW() "
        "ORDER BY COALESCE(last_active_at, created_at) DESC "
        "LIMIT $2 OFFSET $3",
        userId, static_cast<int64_t>(pageSize), offset);

    Json::Value devices(Json::arrayValue);
    for (const auto &row : result) {
      Json::Value device;
      device["session_id"] = row["session_id"].as<std::string>();
      device["device_type"] = row["device_type"].isNull()
                                  ? "unknown"
                                  : row["device_type"].as<std::string>();
      device["device_name"] = row["device_name"].isNull()
                                  ? "未知设备"
                                  : row["device_name"].as<std::string>();
      device["ip_address"] =
          row["ip_address"].isNull() ? "" : row["ip_address"].as<std::string>();
      device["last_active_at"] = row["last_active_at"].isNull()
                                     ? ""
                                     : row["last_active_at"].as<std::string>();
      devices.append(device);
    }

    if (result.empty() && page > 1) {
      callback(ResponseUtil::badRequest("页码超出范围"));
      return;
    }

    const int total = heartlake::utils::extractWindowTotal(result);

    callback(ResponseUtil::success(ResponseUtil::buildCollectionPayload(
        "devices", devices, total, page, pageSize)));
  } catch (const std::exception &e) {
    LOG_ERROR << "getLoginDevices error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::removeDevice(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &sessionId) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    // 直接删除会话记录，避免移除设备后仍出现在设备列表中
    auto result =
        dbClient->execSqlSync("DELETE FROM user_sessions "
                              "WHERE session_id::text = $1 AND user_id = $2 RETURNING session_id",
                              sessionId, userId);

    if (!result.empty()) {
      heartlake::realtime::WebSocketHub::getInstance().disconnect(userId, sessionId);
      Json::Value data;
      data["session_id"] = sessionId;
      data["status"] = "removed";
      callback(ResponseUtil::success(data, "设备已移除"));
    } else {
      callback(ResponseUtil::notFound("设备不存在"));
    }
  } catch (const std::exception &e) {
    LOG_ERROR << "removeDevice error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::getLoginLogs(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");
    const auto [page, pageSize] = safePagination(req);
    const int64_t offset = static_cast<int64_t>(page - 1) * pageSize;

    auto result = dbClient->execSqlSync(
        "SELECT log_id, login_time, ip_address, device_type, location, success, "
        "COUNT(*) OVER() AS total_count "
        "FROM login_logs WHERE user_id = $1 "
        "ORDER BY login_time DESC LIMIT $2 OFFSET $3",
        userId, static_cast<int64_t>(pageSize), offset);

    Json::Value logs(Json::arrayValue);
    for (const auto &row : result) {
      Json::Value log;
      log["log_id"] = row["log_id"].as<std::string>();
      log["login_time"] = row["login_time"].as<std::string>();
      log["ip_address"] =
          row["ip_address"].isNull() ? "" : row["ip_address"].as<std::string>();
      log["device_type"] = row["device_type"].isNull()
                               ? ""
                               : row["device_type"].as<std::string>();
      log["location"] =
          row["location"].isNull() ? "" : row["location"].as<std::string>();
      log["success"] = row["success"].as<bool>();
      logs.append(log);
    }

    if (result.empty() && page > 1) {
      callback(ResponseUtil::badRequest("页码超出范围"));
      return;
    }

    const int total = heartlake::utils::extractWindowTotal(result);

    callback(ResponseUtil::success(ResponseUtil::buildCollectionPayload(
        "logs", logs, total, page, pageSize)));
  } catch (const std::exception &e) {
    LOG_ERROR << "getLoginLogs error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::getSecurityEvents(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");
    const auto [page, pageSize] = safePagination(req);
    const int64_t offset = static_cast<int64_t>(page - 1) * pageSize;

    auto result = dbClient->execSqlSync(
        "SELECT event_id, event_type, description, ip_address, created_at, "
        "COUNT(*) OVER() AS total_count "
        "FROM security_events WHERE user_id = $1 "
        "ORDER BY created_at DESC LIMIT $2 OFFSET $3",
        userId, static_cast<int64_t>(pageSize), offset);

    Json::Value events(Json::arrayValue);
    for (const auto &row : result) {
      Json::Value event;
      event["event_id"] = row["event_id"].as<std::string>();
      event["event_type"] = row["event_type"].as<std::string>();
      event["description"] = row["description"].isNull()
                                 ? ""
                                 : row["description"].as<std::string>();
      event["ip_address"] =
          row["ip_address"].isNull() ? "" : row["ip_address"].as<std::string>();
      event["created_at"] = row["created_at"].as<std::string>();
      events.append(event);
    }

    if (result.empty() && page > 1) {
      callback(ResponseUtil::badRequest("页码超出范围"));
      return;
    }

    const int total = heartlake::utils::extractWindowTotal(result);

    callback(ResponseUtil::success(ResponseUtil::buildCollectionPayload(
        "events", events, total, page, pageSize)));
  } catch (const std::exception &e) {
    LOG_ERROR << "getSecurityEvents error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

// ==================== 隐私设置 ====================

void AccountController::getPrivacySettings(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    auto result = dbClient->execSqlSync(
        "SELECT profile_visibility, show_online_status, allow_friend_request, "
        "allow_message_from_stranger FROM user_privacy_settings WHERE user_id = $1",
        userId);

    Json::Value data;
    if (result.empty()) {
      // 返回默认设置
      data["profile_visibility"] = "public";
      data["show_online_status"] = true;
      data["allow_friend_request"] = true;
      data["allow_message_from_stranger"] = false;
    } else {
      auto row = *safeRow(result);
      data["profile_visibility"] = row["profile_visibility"].as<std::string>();
      data["show_online_status"] = row["show_online_status"].as<bool>();
      data["allow_friend_request"] = row["allow_friend_request"].as<bool>();
      data["allow_message_from_stranger"] =
          row["allow_message_from_stranger"].as<bool>();
    }
    callback(ResponseUtil::success(data));
  } catch (const std::exception &e) {
    LOG_ERROR << "getPrivacySettings error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::updatePrivacySettings(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto json = req->getJsonObject();
    if (!json) {
      callback(ResponseUtil::badRequest("请求体必须是JSON格式"));
      return;
    }

    auto dbClient = drogon::app().getDbClient("default");

    std::string visibility = requireVisibilityField(*json);
    bool showOnline = requireBoolField(*json, "show_online_status");
    bool allowStranger =
        requireBoolField(*json, "allow_message_from_stranger");

    bool allowFriend = true;
    auto existing = dbClient->execSqlSync(
        "SELECT allow_friend_request FROM user_privacy_settings WHERE user_id = $1",
        userId);
    if (!existing.empty() && !existing[0]["allow_friend_request"].isNull()) {
      allowFriend = existing[0]["allow_friend_request"].as<bool>();
    }

    dbClient->execSqlSync(
        "INSERT INTO user_privacy_settings (user_id, profile_visibility, "
        "show_online_status, "
        "allow_friend_request, allow_message_from_stranger) VALUES ($1, $2, "
        "$3, $4, $5) "
        "ON CONFLICT (user_id) DO UPDATE SET profile_visibility = $2, "
        "show_online_status = $3, "
        "allow_friend_request = $4, allow_message_from_stranger = $5",
        userId, visibility, showOnline, allowFriend, allowStranger);

    Json::Value data;
    data["profile_visibility"] = visibility;
    data["show_online_status"] = showOnline;
    data["allow_friend_request"] = allowFriend;
    data["allow_message_from_stranger"] = allowStranger;
    callback(ResponseUtil::success(data, "隐私设置已更新"));
  } catch (const std::invalid_argument &e) {
    LOG_WARN << "updatePrivacySettings validation error: " << e.what();
    callback(ResponseUtil::badRequest(e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "updatePrivacySettings error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::getBlockedUsers(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");
    auto [page, pageSize] = safePagination(req);
    int64_t offset = static_cast<int64_t>(page - 1) * pageSize;

    auto result = dbClient->execSqlSync(
        "SELECT b.blocked_user_id, u.nickname, u.avatar_url, "
        "b.created_at::text AS blocked_at, "
        "COUNT(*) OVER() AS total_count "
        "FROM user_blocks b JOIN users u ON b.blocked_user_id = u.user_id "
        "WHERE b.user_id = $1 ORDER BY b.created_at DESC LIMIT $2 OFFSET $3",
        userId, static_cast<int64_t>(pageSize), offset);

    Json::Value users(Json::arrayValue);
    for (const auto &row : result) {
      Json::Value user;
      user["user_id"] = row["blocked_user_id"].as<std::string>();
      user["nickname"] =
          row["nickname"].isNull() ? "" : row["nickname"].as<std::string>();
      user["avatar_url"] =
          row["avatar_url"].isNull() ? "" : row["avatar_url"].as<std::string>();
      user["blocked_at"] = row["blocked_at"].as<std::string>();
      users.append(user);
    }

    if (result.empty() && page > 1) {
      callback(ResponseUtil::badRequest("页码超出范围"));
      return;
    }

    const int total = heartlake::utils::extractWindowTotal(result);

    callback(ResponseUtil::success(ResponseUtil::buildCollectionPayload(
        "blocked_users", users, total, page, pageSize)));
  } catch (const std::exception &e) {
    LOG_ERROR << "getBlockedUsers error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::blockUser(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &targetUserId) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    if (userId == targetUserId) {
      callback(ResponseUtil::badRequest("不能拉黑自己"));
      return;
    }

    auto dbClient = drogon::app().getDbClient("default");
    auto result = dbClient->execSqlSync(
        "WITH target AS ("
        "  SELECT user_id FROM users WHERE user_id = $2"
        "), inserted AS ("
        "  INSERT INTO user_blocks (user_id, blocked_user_id) "
        "  SELECT $1, user_id FROM target "
        "  ON CONFLICT DO NOTHING "
        "  RETURNING blocked_user_id"
        ") "
        "SELECT EXISTS(SELECT 1 FROM target) AS target_exists, "
        "       EXISTS(SELECT 1 FROM inserted) AS inserted",
        userId, targetUserId);

    if (result.empty() || result[0]["target_exists"].isNull() ||
        !result[0]["target_exists"].as<bool>()) {
      callback(ResponseUtil::notFound("用户不存在"));
      return;
    }

    Json::Value data;
    data["blocked_user_id"] = targetUserId;
    data["target_user_id"] = targetUserId;
    data["status"] = "blocked";
    callback(ResponseUtil::success(data, "用户已拉黑"));
  } catch (const std::exception &e) {
    LOG_ERROR << "blockUser error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::unblockUser(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &targetUserId) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    dbClient->execSqlSync(
        "DELETE FROM user_blocks WHERE user_id = $1 AND blocked_user_id = $2",
        userId, targetUserId);

    Json::Value data;
    data["blocked_user_id"] = targetUserId;
    data["target_user_id"] = targetUserId;
    data["status"] = "unblocked";
    callback(ResponseUtil::success(data, "已取消拉黑"));
  } catch (const std::exception &e) {
    LOG_ERROR << "unblockUser error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

// ==================== 数据管理 ====================

void AccountController::exportData(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    std::string taskId = IdGenerator::generateUUID();

    // 创建导出任务
    dbClient->execSqlSync("INSERT INTO data_export_tasks (task_id, user_id, "
                          "status) VALUES ($1, $2, 'pending')",
                          taskId, userId);

    // 使用 Drogon 异步调度，避免每个导出请求都创建裸线程。
    drogon::async_run([taskId, userId]() -> drogon::Task<void> {
      heartlake::infrastructure::DataExportService::getInstance()
          .processExportTask(taskId, userId);
      co_return;
    });

    Json::Value data;
    data["task_id"] = taskId;
    data["status"] = "pending";
    data["message"] = "数据导出任务已创建，请稍后查询状态";

    callback(ResponseUtil::success(data));
  } catch (const std::exception &e) {
    LOG_ERROR << "exportData error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::downloadExport(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &taskId) {
  const auto user = Validator::getUserId(req);
  if (!user) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  try {
    auto rows = drogon::app().getDbClient("default")->execSqlSync(
        "SELECT payload FROM data_export_tasks WHERE task_id=$1 AND user_id=$2 "
        "AND status='completed' AND expires_at>NOW() AND payload IS NOT NULL", taskId, *user);
    if (rows.empty()) {
      callback(ResponseUtil::notFound("导出不存在或已过期"));
      return;
    }
    auto response = drogon::HttpResponse::newHttpResponse();
    response->setContentTypeCode(drogon::CT_APPLICATION_JSON);
    response->addHeader("Cache-Control", "no-store");
    response->addHeader("Content-Disposition", "attachment; filename=heartlake.json");
    response->setBody(rows[0]["payload"].as<std::string>());
    callback(response);
  } catch (const std::exception &e) {
    LOG_ERROR << "downloadExport error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::getExportStatus(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &taskId) {
  try {
    // BUG-FIX: 使用安全的 safeGetUserId 替代直接 get，避免抛异常导致 500
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto dbClient = drogon::app().getDbClient("default");

    auto result = dbClient->execSqlSync(
        "SELECT task_id, CASE WHEN expires_at<=NOW() THEN 'expired' ELSE status END AS status, "
        "CASE WHEN expires_at>NOW() THEN download_url END AS download_url, created_at, completed_at "
        "FROM data_export_tasks WHERE task_id = $1 AND user_id = $2",
        taskId, userId);

    if (result.empty()) {
      callback(ResponseUtil::notFound("导出任务不存在"));
      return;
    }

    auto row = *safeRow(result);
    Json::Value data;
    data["task_id"] = row["task_id"].as<std::string>();
    data["status"] = row["status"].as<std::string>();
    data["download_url"] = row["download_url"].isNull()
                               ? ""
                               : row["download_url"].as<std::string>();
    data["created_at"] = row["created_at"].as<std::string>();
    data["completed_at"] = row["completed_at"].isNull()
                               ? ""
                               : row["completed_at"].as<std::string>();

    callback(ResponseUtil::success(data));
  } catch (const std::exception &e) {
    LOG_ERROR << "getExportStatus error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::deactivateAccount(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;

    auto json = req->getJsonObject();
    if (!hasCompatibleConfirmation(json.get(), {"DEACTIVATE", "DELETE"})) {
      callback(ResponseUtil::badRequest(
          "confirmation 仅支持 'DEACTIVATE' 或兼容旧值 'DELETE'"));
      return;
    }

    UserSession::deactivate(userId, [callback, userId](bool committed) {
      if (!committed) {
        callback(ResponseUtil::conflict("账号停用失败，请刷新后再试"));
        return;
      }
      heartlake::realtime::WebSocketHub::getInstance().disconnect(userId);
      Json::Value data;
      data["status"] = "deactivated";
      data["recovery_window_days"] = 30;
      callback(ResponseUtil::success(data, "账号已停用，30天内可恢复"));
    });
    SecurityLogger::logEventFromRequest(
        req, userId, SecurityEventType::ACCOUNT_DELETED, SecuritySeverity::HIGH,
        "用户停用账号（30天内可恢复）");

  } catch (const std::exception &e) {
    LOG_ERROR << "deactivateAccount error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}

void AccountController::deleteAccountPermanently(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  try {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
      callback(ResponseUtil::unauthorized("未登录"));
      return;
    }
    auto userId = *userIdOpt;
    auto json = req->getJsonObject();
    if (!hasCompatibleConfirmation(json.get(), {"DELETE"}, false)) {
      callback(ResponseUtil::badRequest("confirmation 必须为 'DELETE'"));
      return;
    }

    auto dbClient = drogon::app().getDbClient("default");
    auto trans = dbClient->newTransaction();

    // 按依赖顺序删除关联数据
    trans->execSqlSync("DELETE FROM notifications WHERE user_id = $1", userId);
    trans->execSqlSync(
        "DELETE FROM user_blocks WHERE user_id = $1 OR blocked_user_id = $1",
        userId);
    trans->execSqlSync("DELETE FROM resonance_points WHERE user_id = $1",
                       userId);
    trans->execSqlSync(
        "DELETE FROM lamp_transfers WHERE from_user_id = $1 OR to_user_id = $1",
        userId);
    trans->execSqlSync("DELETE FROM vip_upgrade_logs WHERE user_id = $1",
                       userId);
    trans->execSqlSync(
        "DELETE FROM user_interaction_history WHERE user_id = $1", userId);
    trans->execSqlSync(
        "DELETE FROM consultation_sessions "
        "WHERE user_id = $1 OR counselor_id = $1",
        userId);
    trans->execSqlSync("DELETE FROM connection_messages WHERE connection_id IN "
                       "(SELECT connection_id FROM connections WHERE user_id "
                       "= $1 OR target_user_id = $1)",
                       userId);
    trans->execSqlSync(
        "DELETE FROM connections WHERE user_id = $1 OR target_user_id = $1",
        userId);
    trans->execSqlSync(
        "DELETE FROM friend_messages WHERE sender_id = $1 OR receiver_id = $1",
        userId);
    trans->execSqlSync(
        "DELETE FROM temp_friends WHERE user1_id = $1 OR user2_id = $1",
        userId);
    trans->execSqlSync(
        "DELETE FROM friends WHERE user_id = $1 OR friend_id = $1", userId);
    trans->execSqlSync(
        "WITH deleted_boats AS ("
        "  DELETE FROM paper_boats "
        "  WHERE sender_id = $1 OR receiver_id = $1 "
        "  RETURNING stone_id, status"
        "), deleted_ripples AS ("
        "  DELETE FROM ripples WHERE user_id = $1 RETURNING stone_id"
        "), changes AS ("
        "  SELECT stone_id, COUNT(*) FILTER (WHERE boat)::int AS boats, "
        "         COUNT(*) FILTER (WHERE NOT boat)::int AS ripples "
        "  FROM (SELECT stone_id, true AS boat FROM deleted_boats "
        "        WHERE COALESCE(status,'active') <> 'deleted' "
        "        UNION ALL SELECT stone_id, false FROM deleted_ripples) d "
        "  GROUP BY stone_id"
        ") "
        // 同条 SQL 的表扫描仍可见被删行，按 RETURNING 的实际数量原子扣减。
        "UPDATE stones s SET boat_count=GREATEST(0,s.boat_count-c.boats), "
        "ripple_count=GREATEST(0,s.ripple_count-c.ripples) "
        "FROM changes c WHERE s.stone_id=c.stone_id AND s.user_id<>$1",
        userId);
    trans->execSqlSync("DELETE FROM stone_embeddings WHERE stone_id IN (SELECT "
                       "stone_id FROM stones WHERE user_id = $1)",
                       userId);
    trans->execSqlSync("DELETE FROM stones WHERE user_id = $1", userId);
    trans->execSqlSync(
        "DELETE FROM reports WHERE reporter_id = $1 OR (target_type = 'user' "
        "AND target_id = $1)",
        userId);
    trans->execSqlSync("DELETE FROM lake_god_messages WHERE user_id = $1",
                       userId);
    trans->execSqlSync("DELETE FROM user_emotion_history WHERE user_id = $1",
                       userId);
    trans->execSqlSync("DELETE FROM emotion_tracking WHERE user_id = $1",
                       userId);
    trans->execSqlSync("DELETE FROM intervention_log WHERE user_id = $1",
                       userId);
    trans->execSqlSync("DELETE FROM user_followups WHERE user_id = $1", userId);
    trans->execSqlSync(
        "DELETE FROM differential_privacy_budget WHERE user_id = $1", userId);
    trans->execSqlSync("DELETE FROM data_export_tasks WHERE user_id = $1",
                       userId);
    trans->execSqlSync("DELETE FROM user_sessions WHERE user_id = $1", userId);
    trans->execSqlSync("DELETE FROM login_logs WHERE user_id = $1", userId);
    trans->execSqlSync("DELETE FROM security_events WHERE user_id = $1",
                       userId);
    trans->execSqlSync("DELETE FROM user_privacy_settings WHERE user_id = $1",
                       userId);
    trans->execSqlSync(
        "DELETE FROM user_similarity WHERE user1_id = $1 OR user2_id = $1",
        userId);
    // 最后删除用户记录，并对不存在目标返回明确错误而不是假成功
    auto deletedUser = trans->execSqlSync(
        "DELETE FROM users WHERE user_id = $1 RETURNING user_id", userId);
    if (deletedUser.empty()) {
      callback(ResponseUtil::notFound("用户不存在"));
      return;
    }

    Json::Value data;
    trans.reset();
    heartlake::realtime::WebSocketHub::getInstance().disconnect(userId);
    data["status"] = "deleted";
    data["deleted"] = true;
    callback(ResponseUtil::success(data, "账号已永久删除"));
  } catch (const std::exception &e) {
    LOG_ERROR << "deleteAccountPermanently error: " << e.what();
    callback(ResponseUtil::internalError());
  }
}
