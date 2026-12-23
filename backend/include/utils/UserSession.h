#pragma once

#include "utils/PasetoUtil.h"
#include <drogon/drogon.h>
#include <stdexcept>

namespace heartlake::utils {
struct UserSession {
    std::string userId;
    std::string sessionId;

    static UserSession parse(const std::string &token) {
        UserSession session;
        session.userId = PasetoUtil::verifyToken(token, PasetoUtil::getKey(), session.sessionId);
        if (session.userId.empty() || session.sessionId.empty())
            throw std::runtime_error("Missing user session");
        return session;
    }

    static constexpr const char *activeSql =
        "SELECT 1 FROM user_sessions s JOIN users u ON u.user_id = s.user_id "
        "WHERE s.session_id = $1::uuid AND s.user_id = $2 AND s.is_active "
        "AND s.refresh_expires_at > NOW() AND u.status = 'active'";

    void requireActive() const {
        auto db = drogon::app().getDbClient("default");
        if (db->execSqlSync(activeSql, sessionId, userId).empty())
            throw std::runtime_error("Inactive session");
    }

    static void deactivate(const std::string &userId,
                           const std::function<void(bool)> &onCommit) {
        auto transaction = drogon::app().getDbClient("default")->newTransaction();
        const auto stopped = transaction->execSqlSync(
            "UPDATE users SET status='deactivated', deactivated_at=NOW(), "
            "updated_at=NOW() WHERE user_id=$1 AND status='active' RETURNING user_id",
            userId);
        if (stopped.empty()) {
            onCommit(false);
            return;
        }
        transaction->execSqlSync(
            "UPDATE user_sessions SET is_active=false WHERE user_id=$1 AND is_active", userId);
        transaction->setCommitCallback(onCommit);
    }
};
} // namespace heartlake::utils
