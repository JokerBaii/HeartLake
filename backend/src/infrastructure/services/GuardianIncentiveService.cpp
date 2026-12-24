/**
 * 守望者激励系统实现
 *
 * 通过"共鸣积分"机制激励用户在社区中传递温暖：
 * - 优质涟漪（RIPPLE_POINTS）和暖心纸船（WARM_BOAT_POINTS * warmthScore）累积积分
 * - 积分达到 GUARDIAN_THRESHOLD 时自动授予"守护者"称号
 * - 守护者积分达到 2 倍阈值后解锁"转赠灯火"功能
 * - 灯火转赠在事务中完成：扣除积分 + 给接收者发放 7 天 VIP + 推送通知
 *
 * 纸船暖心分数经过 clamp(0.2, 1.0) 归一化，避免极端值影响积分公平性。
 */

#include "infrastructure/services/GuardianIncentiveService.h"
#include "infrastructure/services/NotificationPushService.h"
#include "utils/RequestHelper.h"
#include <drogon/drogon.h>
#include <algorithm>
#include <cmath>

using namespace heartlake::utils;

namespace heartlake::infrastructure {

GuardianIncentiveService& GuardianIncentiveService::getInstance() {
    static GuardianIncentiveService instance;
    return instance;
}

int GuardianIncentiveService::warmBoatPoints(float warmthScore) {
    if (!std::isfinite(warmthScore) || warmthScore <= 0.7f) return 0;
    return std::max(1, static_cast<int>(std::round(
        WARM_BOAT_POINTS * std::clamp(warmthScore, 0.2f, 1.0f))));
}

GuardianStats GuardianIncentiveService::getGuardianStats(const std::string& userId) {
    GuardianStats stats;
    stats.userId = userId;
    stats.totalResonancePoints = 0;
    stats.qualityRipples = 0;
    stats.warmBoats = 0;
    stats.isGuardian = false;
    stats.canTransferLamp = false;

    auto db = drogon::app().getDbClient("default");
    try {
        auto result = db->execSqlSync(
            "SELECT "
            "  COALESCE(u.resonance_total, 0) AS total, "
            "  COALESCE(u.is_guardian, false) AS guardian, "
            "  COALESCE(rp.quality_ripples, 0) AS ripples, "
            "  COALESCE(rp.warm_boats, 0) AS boats "
            "FROM users u "
            "LEFT JOIN LATERAL ("
            "  SELECT "
            "    COUNT(*) FILTER (WHERE reason LIKE 'quality_ripple%')::INTEGER AS quality_ripples, "
            "    COUNT(*) FILTER (WHERE reason LIKE 'warm_boat%')::INTEGER AS warm_boats "
            "  FROM resonance_points "
            "  WHERE user_id = u.user_id"
            ") rp ON TRUE "
            "WHERE u.user_id = $1",
            userId
        );

        if (auto rowOpt = safeRow(result)) {
            auto& row = *rowOpt;
            stats.totalResonancePoints = row["total"].as<int>();
            stats.isGuardian = row["guardian"].as<bool>();
            stats.qualityRipples = row["ripples"].isNull() ? 0 : row["ripples"].as<int>();
            stats.warmBoats = row["boats"].isNull() ? 0 : row["boats"].as<int>();
            stats.canTransferLamp = stats.isGuardian && stats.totalResonancePoints >= GUARDIAN_THRESHOLD * 2;
        }
    } catch (const drogon::orm::DrogonDbException& e) {
        LOG_ERROR << "getGuardianStats failed: " << e.base().what();
    }

    return stats;
}

bool GuardianIncentiveService::checkAndGrantGuardian(const std::string& userId) {
    auto db = drogon::app().getDbClient("default");
    try {
        auto granted = db->execSqlSync(
            "UPDATE users SET is_guardian=true, guardian_since=NOW() "
            "WHERE user_id=$1 AND is_guardian IS NOT TRUE AND resonance_total >= $2 RETURNING user_id",
            userId, GUARDIAN_THRESHOLD);
        if (granted.empty()) return false;

        auto& pushService = services::NotificationPushService::getInstance();
        pushService.pushSystemNotice(
            userId,
            "守护者成就达成",
            "感谢你在心湖中传递的温暖。你已成为守护者，继续累积共鸣点后可解锁「转赠灯火」功能。"
        );

        LOG_INFO << "User " << userId << " granted Guardian status";
        return true;
    } catch (const drogon::orm::DrogonDbException& e) {
        LOG_ERROR << "checkAndGrantGuardian failed: " << e.base().what();
    }

    return false;
}

bool GuardianIncentiveService::transferLamp(const std::string& fromUserId, const std::string& toUserId) {
    if (fromUserId == toUserId) return false;
    auto db = drogon::app().getDbClient("default");
    try {
        // 按固定顺序锁定双方，扣分、转赠和日志原子提交，不占用嵌套连接。
        auto sent = db->execSqlSync(R"SQL(
            WITH pair AS MATERIALIZED (
                SELECT user_id, vip_level, vip_expires_at FROM users
                WHERE user_id IN ($1,$2) AND status='active' ORDER BY user_id FOR UPDATE
            ), debit AS (
                UPDATE users SET resonance_total=resonance_total-$3
                WHERE user_id=$1 AND is_guardian AND resonance_total >= $4
                  AND (SELECT count(*) FROM pair)=2
                  AND NOT EXISTS (SELECT 1 FROM pair WHERE user_id=$2 AND vip_level>0 AND vip_expires_at IS NULL)
                RETURNING user_id
            ), gift AS (
                UPDATE users u SET vip_level=GREATEST(u.vip_level,1),
                    vip_expires_at=GREATEST(u.vip_expires_at,NOW()) + INTERVAL '7 days', updated_at=NOW()
                FROM pair p WHERE u.user_id=$2 AND p.user_id=u.user_id AND EXISTS (SELECT 1 FROM debit)
                RETURNING u.user_id,p.vip_level AS old_level,u.vip_level,u.vip_expires_at
            ), log AS (
                INSERT INTO vip_upgrade_logs(user_id,old_vip_level,new_vip_level,upgrade_type,reason,expires_at)
                SELECT user_id,old_level,vip_level,'lamp_transfer','lamp_transfer_from:' || $1,vip_expires_at FROM gift
            )
            INSERT INTO lamp_transfers(from_user_id,to_user_id) SELECT $1,user_id FROM gift RETURNING id
        )SQL", fromUserId, toUserId, GUARDIAN_THRESHOLD, GUARDIAN_THRESHOLD * 2);
        if (sent.empty()) return false;

        auto& pushService = heartlake::services::NotificationPushService::getInstance();
        pushService.pushSystemNotice(
            toUserId,
            "收到一盏灯火",
            "一位守护者将灯火传递给了你。这盏灯为你点亮7天，你可以免费预约心理咨询。"
        );

        LOG_INFO << "Lamp transferred from " << fromUserId << " to " << toUserId;
        return true;
    } catch (const drogon::orm::DrogonDbException& e) {
        LOG_ERROR << "transferLamp failed: " << e.base().what();
        return false;
    }
}

} // namespace heartlake::infrastructure
