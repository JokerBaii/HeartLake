/**
 * @file FriendController.cpp
 * @brief 好友系统控制器 — 基于亲密分的自动关系管理
 *
 * 心湖采用"亲密分自动好友"模式取代传统的手动申请/同意流程：
 * IntimacyService 根据互动频率、涟漪共振、情绪共鸣等多维度指标
 * 至少私聊一次后，亲密分达到阈值（kIntimacyThreshold = 12）自动开启
 * 私聊权限。getFriends 返回按亲密分排序的好友列表（含14维评分明细），
 * removeFriend 仅标记为 hidden 而非真正删除关系。私聊消息通过
 * WebSocket 实时推送，使用协程避免回调嵌套导致的连接池竞争。
 */

#include "interfaces/api/FriendController.h"
#include "interfaces/api/BroadcastWebSocketController.h"
#include "infrastructure/di/ServiceLocator.h"
#include "infrastructure/services/IntimacyService.h"
#include "utils/IdGenerator.h"
#include "utils/RealtimeEvent.h"
#include "utils/RequestHelper.h"
#include "utils/ResponseUtil.h"
#include "utils/Validator.h"
#include <memory>
#include <functional>
#include <algorithm>

using namespace heartlake::controllers;
using namespace heartlake::utils;
static std::string intimacyLevelZh(const std::string& level) {
    if (level == "soulmate") return "灵魂同频";
    if (level == "close") return "深度共鸣";
    if (level == "warm") return "温暖连接";
    return "初识";
}

constexpr double kIntimacyThreshold = 12.0;

// 一次读取两个权限标志，避免在 HTTP 工作线程同步等待两次查询。
static constexpr auto kConversationAccess =
    "SELECT EXISTS(SELECT 1 FROM friends WHERE user_id=$1 AND friend_id=$2 "
    "AND status='removed') AS removed, EXISTS(SELECT 1 FROM temp_friends "
    "WHERE status='active' AND (expires_at IS NULL OR expires_at>NOW()) "
    "AND ((user1_id=$1 AND user2_id=$2) OR (user1_id=$2 AND user2_id=$1))) AS active";

// ==================== 好友请求相关 ====================

void FriendController::sendFriendRequest(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback
) {
    auto json = req->getJsonObject();
    if (!json) {
        callback(ResponseUtil::badRequest("请求体必须是JSON格式"));
        return;
    }

    if (!json->isMember("user_id") && !json->isMember("target_user_id")) {
        callback(ResponseUtil::badRequest("缺少 target_user_id 字段"));
        return;
    }

    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    auto userId = *userIdOpt;
    const std::string targetUserId = json->get("target_user_id", json->get("user_id", "")).asString();
    if (targetUserId.empty()) {
        callback(ResponseUtil::badRequest("target_user_id 不能为空"));
        return;
    }
    if (targetUserId == userId) {
        callback(ResponseUtil::badRequest("不能对自己操作"));
        return;
    }

    try {
        auto db = drogon::app().getDbClient("default");
        auto hiddenResult = db->execSqlSync(
            "SELECT 1 FROM friends WHERE user_id = $1 AND friend_id = $2 AND status = 'removed' LIMIT 1",
            userId, targetUserId
        );
        const bool restoredHiddenFriend = !hiddenResult.empty();
        if (restoredHiddenFriend) {
            db->execSqlSync(
                "DELETE FROM friends WHERE user_id = $1 AND friend_id = $2 AND status = 'removed'",
                userId, targetUserId
            );
        }

        auto& intimacy = heartlake::infrastructure::IntimacyService::getInstance();
        const double score = intimacy.getIntimacyScore(userId, targetUserId);

        Json::Value data;
        data["mode"] = "intimacy_auto";
        data["from_user_id"] = userId;
        data["to_user_id"] = targetUserId;
        data["peer_id"] = targetUserId;
        data["user_id"] = targetUserId;
        data["friend_id"] = targetUserId;
        data["friend_user_id"] = targetUserId;
        data["intimacy_score"] = score;
        data["intimacy_level"] = heartlake::infrastructure::IntimacyService::levelFromScore(score);
        data["intimacy_label"] = intimacyLevelZh(data["intimacy_level"].asString());
        data["can_chat"] = score >= kIntimacyThreshold;
        data["restored_hidden_friend"] = restoredHiddenFriend;

        if (restoredHiddenFriend) {
            callback(ResponseUtil::success(
                data,
                "已恢复该好友显示，关系由亲密分自动判定"
            ));
            return;
        }

        callback(ResponseUtil::badRequest("当前关系模式不支持好友申请"));
    } catch (const std::exception& e) {
        LOG_ERROR << "Error in sendFriendRequest(auto mode): " << e.what();
        callback(ResponseUtil::internalError("获取亲密分失败"));
    }
}

void FriendController::acceptFriendRequest(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback,
    const std::string& userId
) {
    (void)userId;
    if (!Validator::getUserId(req)) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    callback(ResponseUtil::badRequest("当前关系模式不支持接受好友申请"));
}

void FriendController::rejectFriendRequest(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback,
    const std::string& userId
) {
    (void)userId;
    if (!Validator::getUserId(req)) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    callback(ResponseUtil::badRequest("当前关系模式不支持拒绝好友申请"));
}

void FriendController::removeFriend(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback,
    const std::string& friendId
) {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    auto userId = *userIdOpt;

    drogon::async_run([userId, friendId, callback]() -> drogon::Task<void> {
        try {
            auto db = drogon::app().getDbClient("default");
            // 亲密分自动好友模式下，删除操作语义为“仅自己隐藏该好友”
            co_await db->execSqlCoro(
                "INSERT INTO friends (friendship_id, user_id, friend_id, status, created_at) "
                "VALUES ($1, $2, $3, 'removed', NOW()) "
                "ON CONFLICT (user_id, friend_id) DO UPDATE SET status = 'removed', created_at = NOW()",
                utils::IdGenerator::generateUUID(), userId, friendId
            );

            Json::Value result;
            result["success"] = true;
            result["mode"] = "intimacy_auto_hidden";
            result["friend_id"] = friendId;
            result["friend_user_id"] = friendId;
            result["user_id"] = friendId;
            result["peer_id"] = friendId;
            Json::Value wsMsg;
            wsMsg["friend_id"] = friendId;
            wsMsg["friend_user_id"] = friendId;
            wsMsg["user_id"] = friendId;
            wsMsg["peer_id"] = friendId;
            wsMsg["triggered_by"] = userId;
            BroadcastWebSocketController::sendToUser(
                userId,
                buildRealtimeEvent("friend_removed", std::move(wsMsg)));
            callback(ResponseUtil::success(result, "已从好友列表移除"));
        } catch (const std::exception& e) {
            LOG_ERROR << "Error in removeFriend: " << e.what();
            callback(ResponseUtil::internalError("删除好友失败"));
        }
    });
}

// ==================== 好友列表相关 ====================

void FriendController::getFriends(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback
) {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    const auto userId = *userIdOpt;

    try {
        int limit = 80;
        if (auto p = req->getParameter("limit"); !p.empty()) {
            limit = safeInt(p, 80);
        }
        limit = std::clamp(limit, 1, 200);

        auto& intimacy = heartlake::infrastructure::IntimacyService::getInstance();
        auto peers = intimacy.getTopIntimacyPeers(userId, limit, kIntimacyThreshold);
        Json::Value friends(Json::arrayValue);
        for (const auto& peer : peers) {
            Json::Value item;
            item["friendship_id"] = "intimacy_auto:" + peer.userId;
            item["friend_id"] = peer.userId;
            item["friend_user_id"] = peer.userId;
            item["user_id"] = peer.userId;
            item["username"] = peer.username;
            item["nickname"] = peer.nickname;
            item["avatar_url"] = peer.avatarUrl;
            item["avatarUrl"] = peer.avatarUrl;
            item["is_anonymous"] = peer.isAnonymous;
            item["is_identity_visible"] = true;
            item["status"] = "intimacy_auto";
            item["intimacy_score"] = peer.intimacyScore;
            item["intimacy_level"] = peer.intimacyLevel;
            item["intimacy_label"] = intimacyLevelZh(peer.intimacyLevel);
            item["interaction_count"] = peer.interactionCount;
            item["boat_comments"] = peer.boatComments;
            item["ripple_count"] = peer.rippleCount;
            item["last_interacted_at"] = peer.lastInteractedAt;
            item["ai_compatibility"] = peer.aiCompatibility;
            Json::Value breakdown;
            breakdown["interaction_strength"] = peer.interactionStrength;
            breakdown["reciprocity_score"] = peer.reciprocityScore;
            breakdown["co_ripple_score"] = peer.coRippleScore;
            breakdown["mood_resonance"] = peer.moodResonance;
            breakdown["semantic_similarity"] = peer.semanticSimilarity;
            breakdown["emotion_trend_alignment"] = peer.emotionTrendAlignment;
            breakdown["dialogue_cohesion"] = peer.dialogueCohesion;
            breakdown["response_agility"] = peer.responseAgility;
            breakdown["graph_affinity"] = peer.graphAffinity;
            breakdown["emotion_synchrony"] = peer.emotionSynchrony;
            breakdown["freshness_score"] = peer.freshnessScore;
            breakdown["temporal_diversity"] = peer.temporalDiversity;
            breakdown["anti_gaming_penalty"] = peer.antiGamingPenalty;
            breakdown["behavior_health"] = peer.behaviorHealth;
            item["score_breakdown"] = breakdown;
            item["can_chat"] = peer.canChat;
            item["ttl_seconds"] = Json::Int64(-1);
            friends.append(item);
        }

        Json::Value data = ResponseUtil::buildCollectionPayload(
            "friends",
            friends,
            static_cast<int>(friends.size()),
            1,
            std::max(1, static_cast<int>(friends.size()))
        );
        data["mode"] = "intimacy_auto";
        callback(ResponseUtil::success(data, "好友关系已由亲密分自动生成"));
    } catch (const std::exception& e) {
        LOG_ERROR << "Error in getFriends(intimacy mode): " << e.what();
        callback(ResponseUtil::internalError("获取亲密关系失败"));
    }
}

void FriendController::getPendingRequests(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback
) {
    if (!Validator::getUserId(req)) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    callback(ResponseUtil::badRequest("当前关系模式不提供待处理好友申请列表"));
}

// ==================== 好友消息相关 ====================

static Json::Value messagePayload(const drogon::orm::Row& row) {
    Json::Value msg;
    msg["id"] = row["id"].as<int>();
    msg["message_id"] = msg["id"];
    for (const auto* key : {"sender_id", "receiver_id", "content", "created_at", "client_message_id"}) {
        if (!row[key].isNull()) msg[key] = row[key].as<std::string>();
    }
    msg["message_type"] = "text";
    if (!row["media_id"].isNull()) {
        msg["media_id"] = row["media_id"].as<std::string>();
        msg["media_url"] = row["path"].as<std::string>();
        msg["message_type"] = row["media_type"].as<std::string>();
        msg["size_bytes"] = Json::Int64(row["size_bytes"].as<int64_t>());
    }
    return msg;
}

void FriendController::sendMessage(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback,
    const std::string& friendId
) {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    auto userId = *userIdOpt;

    auto json = req->getJsonObject();
    if (!json || !json->isObject() ||
        !json->get("content", "").isString() ||
        !json->get("media_id", "").isString() ||
        !json->get("client_message_id", "").isString()) {
        callback(ResponseUtil::badRequest("消息字段格式错误"));
        return;
    }
    const auto content = json->get("content", "").asString();
    const auto mediaId = json->get("media_id", "").asString();
    const auto clientId = json->get("client_message_id", "").asString();
    if ((content.find_first_not_of(" \t\r\n") == std::string::npos && mediaId.empty()) ||
        content.size() > 8000 || mediaId.size() > 128 || clientId.size() > 80 ||
        friendId == userId) {
        callback(ResponseUtil::badRequest("请检查消息内容、附件或收件人"));
        return;
    }

    drogon::async_run([userId, friendId, content, mediaId, clientId, callback]() -> drogon::Task<void> {
        try {
            auto db = drogon::app().getDbClient("default");
            auto access = co_await db->execSqlCoro(kConversationAccess, userId, friendId);
            if (access[0]["removed"].as<bool>()) {
                callback(ResponseUtil::forbidden("你已移除此好友，暂不可私聊"));
                co_return;
            }
            const bool hasTempFriendship = access[0]["active"].as<bool>();
            double score = 0.0;
            if (!hasTempFriendship) {
                auto& intimacy = heartlake::infrastructure::IntimacyService::getInstance();
                score = co_await intimacy.getIntimacyScoreCoro(userId, friendId);
            }
            if (!hasTempFriendship && score < kIntimacyThreshold) {
                callback(ResponseUtil::forbidden("亲密分不足，暂不可私聊（>=12可开启）"));
                co_return;
            }

            const auto notificationId = IdGenerator::generateNotificationId();
            auto saved = co_await db->execSqlCoro(
                "WITH sent AS ("
                "INSERT INTO friend_messages(sender_id,receiver_id,content,client_message_id,media_id) "
                "SELECT $1::varchar,$2::varchar,$3::text,NULLIF($4,''),NULLIF($5,'') "
                "WHERE $5='' OR EXISTS (SELECT 1 FROM media_uploads WHERE media_id=$5 AND owner_id=$1) "
                "ON CONFLICT (sender_id,client_message_id) DO NOTHING RETURNING *), "
                "notice AS (INSERT INTO notifications(notification_id,user_id,type,title,content,related_id,related_type,created_at) "
                "SELECT $6,receiver_id,'message','新私信','你收到了一条新私信',sender_id,'user',created_at FROM sent) "
                "SELECT m.*,u.path,u.media_type,u.size_bytes FROM sent m LEFT JOIN media_uploads u USING(media_id)",
                userId, friendId, content, clientId, mediaId, notificationId);
            const bool inserted = !saved.empty();
            if (!inserted && !clientId.empty()) {
                // 冲突后使用新语句快照读取并发事务提交的原消息。
                saved = co_await db->execSqlCoro(
                    "SELECT m.*,u.path,u.media_type,u.size_bytes FROM friend_messages m "
                    "LEFT JOIN media_uploads u USING(media_id) WHERE m.sender_id=$1 AND m.client_message_id=$2",
                    userId, clientId);
            }
            if (saved.empty()) {
                callback(ResponseUtil::badRequest("附件不存在或不属于当前账号"));
                co_return;
            }
            auto data = messagePayload(saved[0]);
            if (data["receiver_id"].asString() != friendId || data["content"].asString() != content ||
                data.get("media_id", "").asString() != mediaId) {
                callback(ResponseUtil::conflict("消息编号已用于其他消息"));
                co_return;
            }
            if (inserted) {
                try {
                    Json::Value notice;
                    notice["notification_id"] = notificationId;
                    notice["notification_type"] = "message";
                    notice["content"] = "你收到了一条新私信";
                    notice["related_id"] = userId;
                    notice["related_type"] = "user";
                    notice["created_at"] = data["created_at"];
                    BroadcastWebSocketController::sendToUser(
                        friendId, buildRealtimeEvent("new_notification", std::move(notice)));
                    auto event = data;
                    event["friend_id"] = userId;
                    event["peer_id"] = userId;
                    BroadcastWebSocketController::sendToUser(
                        friendId, buildRealtimeEvent("new_friend_message", std::move(event)));
                } catch (const std::exception& e) {
                    LOG_ERROR << "Message persisted but push failed: " << e.what();
                }
            }
            data["friend_id"] = friendId;
            data["friend_user_id"] = friendId;
            data["peer_id"] = friendId;
            data["status"] = "sent";
            data["chat_mode"] = hasTempFriendship ? "temp_friend" : "friend";
            callback(ResponseUtil::success(data, "消息已发送"));
        } catch (const std::exception& e) {
            LOG_ERROR << "Error in sendMessage: " << e.what();
            callback(ResponseUtil::internalError("发送消息失败"));
        }
    });
}

void FriendController::getMessages(
    const HttpRequestPtr& req,
    std::function<void(const HttpResponsePtr&)>&& callback,
    const std::string& friendId
) {
    auto userIdOpt = Validator::getUserId(req);
    if (!userIdOpt) {
        callback(ResponseUtil::unauthorized("用户未认证"));
        return;
    }
    auto userId = *userIdOpt;

    const auto [page, size] = safePagination(req, 1, 50);
    // 旧客户端没有翻页入口，保留之前的默认窗口。
    const int limit = req->getParameter("page").empty() &&
                      req->getParameter("page_size").empty() ? 200 : size;
    drogon::async_run([userId, friendId, callback, page, limit]() -> drogon::Task<void> {
        try {
            auto db = drogon::app().getDbClient("default");
            auto access = co_await db->execSqlCoro(kConversationAccess, userId, friendId);
            if (access[0]["removed"].as<bool>()) {
                callback(ResponseUtil::forbidden("你已移除此好友，无法查看私聊"));
                co_return;
            }
            const bool hasTempFriendship = access[0]["active"].as<bool>();
            double score = 0.0;
            if (!hasTempFriendship) {
                auto& intimacy = heartlake::infrastructure::IntimacyService::getInstance();
                score = co_await intimacy.getIntimacyScoreCoro(userId, friendId);
            }
            if (!hasTempFriendship && score < kIntimacyThreshold) {
                callback(ResponseUtil::forbidden("亲密分不足，暂不可查看私聊（>=12可开启）"));
                co_return;
            }

            auto r = co_await db->execSqlCoro(
                "WITH history AS NOT MATERIALIZED (SELECT m.* FROM friend_messages m "
                "WHERE LEAST(sender_id, receiver_id)=LEAST($1::varchar,$2::varchar) "
                "AND GREATEST(sender_id, receiver_id)=GREATEST($1::varchar,$2::varchar) "
                "), recent AS (SELECT * FROM history ORDER BY created_at DESC, id DESC LIMIT $3 OFFSET $4) "
                "SELECT recent.*, totals.total, u.path, u.media_type, u.size_bytes "
                "FROM (SELECT COUNT(*) AS total FROM history) totals LEFT JOIN recent ON TRUE "
                "LEFT JOIN media_uploads u USING(media_id) ORDER BY recent.created_at ASC, recent.id ASC",
                userId, friendId, int64_t(limit), int64_t(page-1)*limit);
            Json::Value messages(Json::arrayValue);
            for (const auto& row : r) {
                if (!row["id"].isNull()) messages.append(messagePayload(row));
            }
            callback(ResponseUtil::success(
                ResponseUtil::buildCollectionPayload(
                    "messages",
                    messages,
                    r.empty() ? 0 : r[0]["total"].as<int>(), page, limit
                )
            ));
        } catch (const std::exception& e) {
            LOG_ERROR << "Error in getMessages: " << e.what();
            callback(ResponseUtil::internalError("获取消息失败"));
        }
    });
}
