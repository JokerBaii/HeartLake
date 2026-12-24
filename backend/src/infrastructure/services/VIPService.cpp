/**
 * VIP 会员服务实现
 *
 * 心湖的"灯火"机制——为情绪低落的用户提供免费心理咨询等关怀权益。
 *
 * 自动关怀统一由 EmotionTrackingService 处理。
 *
 * 权益体系：
 * - 基于 vip_privileges 表的 RBAC 权益控制
 * - 支持使用次数限制（max_usage / 30 天滚动窗口）
 * - AI 评论频率提升（普通 2h → VIP 30min）
 * - 免费心理咨询预约（每期 VIP 1 次）
 *
 * 过期保护：有进行中的咨询预约时延长 VIP 有效期，不中断服务。
 * 仅正等级且未设截止时间的账号为永久 VIP。
 */

#include "infrastructure/services/VIPService.h"
#include "utils/IdGenerator.h"
#include "utils/RequestHelper.h"
#include <drogon/drogon.h>
#include <json/json.h>
#include <ctime>

using namespace heartlake::services;
using namespace heartlake::utils;
using namespace drogon;

namespace {
bool isVipActiveByExpiry(std::time_t expiresAt) {
    return expiresAt > std::time(nullptr);
}

bool resolveVipPrivilege(
    const drogon::orm::DbClientPtr& dbClient,
    const std::string& userId,
    const std::string& privilegeKey
) {
    auto userResult = dbClient->execSqlSync(
        "SELECT vip_level, EXTRACT(EPOCH FROM vip_expires_at)::bigint AS vip_expires_at FROM users WHERE user_id = $1",
        userId
    );

    if (userResult.empty()) {
        return false;
    }

    const auto vipLevel = userResult[0]["vip_level"].as<int>();
    if (vipLevel <= 0) {
        return false;
    }

    if (!userResult[0]["vip_expires_at"].isNull()) {
        const auto expiresAt = userResult[0]["vip_expires_at"].as<std::time_t>();
        if (!isVipActiveByExpiry(expiresAt)) {
            return false;
        }
    }

    auto privilegeResult = dbClient->execSqlSync(
        "SELECT vip_level_required, is_active FROM vip_privileges WHERE privilege_key = $1",
        privilegeKey
    );

    if (privilegeResult.empty()) {
        LOG_WARN << "Unknown privilege key: " << privilegeKey;
        return false;
    }

    const bool isActive = privilegeResult[0]["is_active"].as<bool>();
    const int requiredLevel = privilegeResult[0]["vip_level_required"].as<int>();
    return isActive && (vipLevel >= requiredLevel);
}
}  // namespace

bool VIPService::hasPrivilege(
    const std::string& userId,
    const std::string& privilegeKey
) {
    auto dbClient = app().getDbClient();

    try {
        return resolveVipPrivilege(dbClient, userId, privilegeKey);
    } catch (const std::exception& e) {
        LOG_ERROR << "Error checking privilege for user " << userId << ": " << e.what();
        return false;
    }
}

std::vector<std::string> VIPService::getUserPrivileges(const std::string& userId) {
    std::vector<std::string> privileges;
    auto dbClient = app().getDbClient();

    try {
        // 查询用户VIP等级
        auto userResult = dbClient->execSqlSync(
            "SELECT vip_level, EXTRACT(EPOCH FROM vip_expires_at)::bigint AS vip_expires_at FROM users WHERE user_id = $1",
            userId
        );

        if (userResult.size() == 0) {
            return privileges;
        }

        int vipLevel = userResult[0]["vip_level"].as<int>();

        // 检查VIP是否过期
        if (!userResult[0]["vip_expires_at"].isNull()) {
            auto expiresAt = userResult[0]["vip_expires_at"].as<std::time_t>();
            if (!isVipActiveByExpiry(expiresAt)) {
                return privileges;  // VIP已过期
            }
        }

        if (vipLevel <= 0) {
            return privileges;  // 不是VIP
        }

        // 查询所有可用特权
        auto privilegeResult = dbClient->execSqlSync(
            "SELECT privilege_key FROM vip_privileges "
            "WHERE is_active = true AND vip_level_required <= $1",
            vipLevel
        );

        for (size_t i = 0; i < privilegeResult.size(); ++i) {
            privileges.push_back(privilegeResult[i]["privilege_key"].as<std::string>());
        }

        return privileges;
    } catch (const std::exception& e) {
        LOG_ERROR << "Error getting privileges for user " << userId << ": " << e.what();
        return privileges;
    }
}

bool VIPService::isVIPExpired(const std::string& userId) {
    auto dbClient = app().getDbClient();

    try {
        auto result = dbClient->execSqlSync(
            "SELECT vip_level, EXTRACT(EPOCH FROM vip_expires_at)::bigint AS vip_expires_at FROM users WHERE user_id = $1",
            userId
        );

        if (result.size() == 0) {
            return true;
        }

        auto row = *safeRow(result);
        int vipLevel = row["vip_level"].as<int>();
        if (vipLevel <= 0) {
            return true;  // 不是VIP
        }

        if (row["vip_expires_at"].isNull()) {
            return false;  // 永久VIP
        }

        auto expiresAt = row["vip_expires_at"].as<std::time_t>();
        if (isVipActiveByExpiry(expiresAt)) {
            return false;  // 未过期
        }

        // 检查是否有进行中的咨询预约，保护"灯"权限
        auto activeResult = dbClient->execSqlSync(
            "SELECT COUNT(*) as cnt FROM counseling_appointments "
            "WHERE user_id = $1 AND status IN ('scheduled', 'in_progress') "
            "AND is_free_vip = true",
            userId
        );
        if (safeCount(activeResult, "cnt") > 0) {
            return false;  // 有活跃咨询，延长VIP有效期
        }

        return true;
    } catch (const std::exception& e) {
        LOG_ERROR << "Error checking VIP expiration for user " << userId << ": " << e.what();
        return true;
    }
}

Json::Value VIPService::getVIPStatus(const std::string& userId) {
    Json::Value status;
    auto dbClient = app().getDbClient();
    Json::Value privilegesArray(Json::arrayValue);

    status["is_vip"] = false;
    status["vip_level"] = 0;
    status["days_left"] = 0;
    status["is_permanent"] = false;
    status["expires_at"] = Json::Value(Json::nullValue);
    status["privileges"] = privilegesArray;

    try {
        auto result = dbClient->execSqlSync(
            "SELECT vip_level, FLOOR(EXTRACT(EPOCH FROM vip_expires_at))::bigint AS vip_expires_at, "
            "CEIL(EXTRACT(EPOCH FROM (vip_expires_at - NOW())) / 86400)::int AS days_left "
            "FROM users WHERE user_id = $1",
            userId
        );

        if (result.size() == 0) {
            return status;
        }

        auto row = *safeRow(result);
        int vipLevel = row["vip_level"].as<int>();

        if (vipLevel > 0) {
            if (row["vip_expires_at"].isNull()) {
                status["is_vip"] = true;
                status["is_permanent"] = true;
            } else {
                auto expiresAt = row["vip_expires_at"].as<std::time_t>();
                const int daysLeft = row["days_left"].as<int>();
                if (daysLeft > 0) {
                    status["is_vip"] = true;
                    status["expires_at"] = static_cast<Json::Int64>(expiresAt);
                    status["days_left"] = daysLeft;
                }
            }
        }

        if (!status["is_vip"].asBool()) return status;
        status["vip_level"] = vipLevel;
        // 获取用户的所有权益
        auto privileges = getUserPrivileges(userId);
        privilegesArray = Json::Value(Json::arrayValue);
        for (const auto& priv : privileges) {
            privilegesArray.append(priv);
        }
        status["privileges"] = privilegesArray;

        return status;
    } catch (const std::exception& e) {
        LOG_ERROR << "Error getting VIP status for user " << userId << ": " << e.what();
        status["error"] = "VIP status query failed";
        return status;
    }
}

bool VIPService::checkAndRecordPrivilegeUsage(
    const std::string& userId,
    const std::string& privilegeKey,
    const std::string& metadata
) {
    auto dbClient = app().getDbClient();

    try {
        // 1. 检查用户是否有该权益
        if (!resolveVipPrivilege(dbClient, userId, privilegeKey)) {
            return false;
        }

        // 2. 获取权益配置
        auto configResult = dbClient->execSqlSync(
            "SELECT config FROM vip_privileges WHERE privilege_key = $1",
            privilegeKey
        );

        if (configResult.size() == 0) {
            return false;
        }

        // 3. 检查使用次数限制（如果有）
        std::string configJson = configResult[0]["config"].as<std::string>();
        Json::Value config;
        Json::Reader reader;

        if (reader.parse(configJson, config)) {
            if (config.isMember("max_usage")) {
                int maxUsage = config["max_usage"].asInt();

                // 查询当前使用次数
                auto usageResult = dbClient->execSqlSync(
                    "SELECT COALESCE(SUM(usage_count), 0) as total FROM vip_privilege_usage "
                    "WHERE user_id = $1 AND privilege_key = $2 "
                    "AND created_at >= NOW() - INTERVAL '30 days'",
                    userId,
                    privilegeKey
                );

                int currentUsage = safeCount(usageResult);
                if (currentUsage >= maxUsage) {
                    LOG_WARN << "User " << userId << " exceeded usage limit for " << privilegeKey;
                    return false;
                }
            }
        }

        // 4. 记录使用
        std::string metadataValue = metadata.empty() ? "{}" : metadata;
        dbClient->execSqlSync(
            "INSERT INTO vip_privilege_usage (user_id, privilege_key, usage_count, metadata) "
            "VALUES ($1, $2, 1, $3::jsonb) "
            "ON CONFLICT (user_id, privilege_key) DO UPDATE SET "
            "usage_count = vip_privilege_usage.usage_count + 1, "
            "last_used_at = NOW()",
            userId,
            privilegeKey,
            metadataValue
        );

        LOG_DEBUG << "Recorded privilege usage: " << privilegeKey << " for user " << userId;
        return true;
    } catch (const std::exception& e) {
        LOG_ERROR << "Error checking privilege usage for user " << userId << ": " << e.what();
        return false;
    }
}

float VIPService::getAICommentFrequency(const std::string& userId) {
    auto dbClient = app().getDbClient();

    try {
        // 检查用户是否是VIP
        if (!resolveVipPrivilege(dbClient, userId, "ai_comment_frequent")) {
            // 普通用户：2小时一次
            return 2.0f;
        }

        // VIP用户：0.5小时（30分钟）一次
        return 0.5f;
    } catch (const std::exception& e) {
        LOG_ERROR << "Error getting AI comment frequency for user " << userId << ": " << e.what();
        throw;
    }
}

static bool hasQuota(const orm::DbClientPtr& dbClient, const std::string& userId) {
    if (!resolveVipPrivilege(dbClient, userId, "free_counseling")) return false;
    auto used = dbClient->execSqlSync(
        "SELECT 1 FROM counseling_appointments WHERE user_id=$1 AND is_free_vip "
        "AND created_at >= NOW() - INTERVAL '30 days' LIMIT 1", userId);
    return used.empty();
}

bool VIPService::hasFreeCounselingQuota(const std::string& userId) {
    try {
        return hasQuota(app().getDbClient(), userId);
    } catch (const std::exception& e) {
        LOG_ERROR << "Error checking free counseling quota for user " << userId << ": " << e.what();
        return false;
    }
}

std::string VIPService::bookCounseling(
    const std::string& userId,
    const std::string& appointmentTime,
    bool isFreeVIP
) {
    auto dbClient = app().getDbClient();

    try {
        auto tx = dbClient->newTransaction();
        if (isFreeVIP) {
            // 先取行锁，再用新的 READ COMMITTED 快照检查，避免并发重复预约。
            tx->execSqlSync("SELECT user_id FROM users WHERE user_id=$1 FOR UPDATE", userId);
            if (!hasQuota(tx, userId)) return "";
        }

        // 2. 生成预约ID
        std::string appointmentId = "appt_" + utils::IdGenerator::generateNotificationId().substr(6);

        // 3. 创建预约记录
        tx->execSqlSync(
            "INSERT INTO counseling_appointments "
            "(appointment_id, user_id, appointment_time, status, is_free_vip) "
            "VALUES ($1, $2, $3::timestamptz, 'scheduled', $4)",
            appointmentId,
            userId,
            appointmentTime,
            isFreeVIP
        );

        if (isFreeVIP) {
            tx->execSqlSync(
                "INSERT INTO vip_privilege_usage(user_id,privilege_key,usage_count,metadata) "
                "VALUES ($1,'free_counseling',1,jsonb_build_object('appointment_id',$2::text)) "
                "ON CONFLICT(user_id,privilege_key) DO UPDATE SET usage_count=1, "
                "metadata=EXCLUDED.metadata, created_at=NOW(), last_used_at=NOW()",
                userId, appointmentId);
        }

        // 5. 发送预约确认通知
        std::string notificationId = utils::IdGenerator::generateNotificationId();
        std::string content = isFreeVIP
            ? "您的VIP免费心理咨询已预约成功！预约时间：" + appointmentTime
            : "您的心理咨询已预约成功！预约时间：" + appointmentTime;

        tx->execSqlSync(
            "INSERT INTO notifications (notification_id, user_id, type, title, content, related_id) "
            "VALUES ($1, $2, 'system', '预约确认', $3, $4)",
            notificationId,
            userId,
            content,
            appointmentId
        );

        LOG_INFO << "Counseling appointment created: " << appointmentId
                 << " for user " << userId << " (free: " << isFreeVIP << ")";

        return appointmentId;
    } catch (const std::exception& e) {
        LOG_ERROR << "Error booking counseling for user " << userId << ": " << e.what();
        return "";
    }
}
