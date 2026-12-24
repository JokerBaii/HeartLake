/**
 * InteractionController 模块实现
 */

#include "interfaces/api/InteractionController.h"
#include "application/InteractionApplicationService.h"
#include "infrastructure/di/ServiceLocator.h"
#include "interfaces/api/BroadcastWebSocketController.h"
#include "utils/AdminRealtimeNotifier.h"
#include "utils/ContentFilter.h"
#include "utils/RealtimeEvent.h"
#include "utils/RequestHelper.h"
#include "utils/ResponseUtil.h"
#include "utils/Validator.h"
#include <memory>

using namespace heartlake::controllers;
using namespace heartlake::utils;
using namespace heartlake::application;

// 全局ApplicationService实例
static std::shared_ptr<InteractionApplicationService> getInteractionService() {
  return heartlake::core::di::ServiceLocator::instance()
      .resolve<InteractionApplicationService>();
}

// ==================== 涟漪相关 ====================

void InteractionController::createRipple(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &stoneId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto service = getInteractionService();
    auto result = service->createRipple(stoneId, userId);
    bool alreadyRippled = result.get("already_rippled", false).asBool();

    // 仅首次涟漪才广播，重复操作按幂等成功返回
    if (!alreadyRippled) {
      int rippleCount = result["ripple_count"].asInt();

      Json::Value broadcastMsg;
      broadcastMsg["stone_id"] = stoneId;
      broadcastMsg["ripple_count"] = rippleCount;
      broadcastMsg["triggered_by"] = userId;
      broadcastMsg["sender_id"] = userId;
      broadcastMsg["stone_owner_id"] =
          result.get("stone_owner_id", "").asString();
      BroadcastWebSocketController::broadcast(
          buildRealtimeEvent("ripple_update", std::move(broadcastMsg)));

      const auto stoneOwnerId = result.get("stone_owner_id", "").asString();
      if (!stoneOwnerId.empty() && stoneOwnerId != userId) {
        Json::Value notifyMsg;
        const auto notificationId =
            result.get("notification_id", "").asString();
        notifyMsg["notification_id"] = notificationId;
        notifyMsg["notification_type"] = "ripple";
        notifyMsg["content"] = "有人给你的石头点了涟漪";
        notifyMsg["stone_id"] = stoneId;
        notifyMsg["related_id"] = stoneId;
        notifyMsg["related_type"] = "stone";
        notifyMsg["from_user_id"] = userId;
        notifyMsg["ripple_count"] = rippleCount;
        BroadcastWebSocketController::sendToUser(
            stoneOwnerId,
            buildRealtimeEvent("new_notification", std::move(notifyMsg)));
      }

      heartlake::utils::broadcastAdminRealtimeStatsUpdate("ripple_update");
    }

    callback(ResponseUtil::success(result, alreadyRippled ? "已经点过涟漪了"
                                                          : "涟漪成功"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in createRipple: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in createRipple: " << e.what();
    callback(ResponseUtil::internalError("创建涟漪失败"));
  }
}

void InteractionController::deleteRipple(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &rippleId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto service = getInteractionService();
    auto result = service->deleteRipple(rippleId, userId);

    // 广播涟漪删除事件
    std::string stoneId = result.get("stone_id", "").asString();
    if (!stoneId.empty()) {
      const int rippleCount = result.get("ripple_count", 0).asInt();

      Json::Value broadcastMsg;
      broadcastMsg["stone_id"] = stoneId;
      broadcastMsg["ripple_id"] = rippleId;
      broadcastMsg["ripple_count"] = rippleCount;
      broadcastMsg["triggered_by"] = userId;
      broadcastMsg["sender_id"] = userId;
      broadcastMsg["stone_owner_id"] =
          result.get("stone_owner_id", "").asString();
      const auto event =
          buildRealtimeEvent("ripple_deleted", std::move(broadcastMsg));
      BroadcastWebSocketController::sendToRoom("stone:" + stoneId, event);
      BroadcastWebSocketController::broadcast(event);
      heartlake::utils::broadcastAdminRealtimeStatsUpdate("ripple_deleted");
    }

    callback(ResponseUtil::success(Json::Value(), "删除涟漪成功"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in deleteRipple: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in deleteRipple: " << e.what();
    callback(ResponseUtil::internalError("删除涟漪失败"));
  }
}

void InteractionController::getMyRipples(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto [page, pageSize] = safePagination(req);

    auto service = getInteractionService();
    auto result = service->getMyRipples(userId, page, pageSize);

    callback(ResponseUtil::success(result));

  } catch (const std::exception &e) {
    LOG_ERROR << "Error in getMyRipples: " << e.what();
    callback(ResponseUtil::internalError("获取我的涟漪失败"));
  }
}

// ==================== 纸船相关 ====================

void InteractionController::createBoat(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &stoneId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto json = req->getJsonObject();
    if (!json) {
      callback(ResponseUtil::badRequest("请求体必须是JSON格式"));
      return;
    }

    if (!json->isMember("content")) {
      callback(ResponseUtil::badRequest("缺少content字段"));
      return;
    }

    std::string content = (*json)["content"].asString();
    if (content.empty()) {
      callback(ResponseUtil::badRequest("content不能为空"));
      return;
    }

    const auto safetyLevel = ContentFilter::checkContentSafety(content);
    if (safetyLevel == "high_risk") {
      Json::Value warning;
      warning["message"] = ContentFilter::getMentalHealthTip();
      callback(
          ResponseUtil::error(403, "检测到高危内容，请寻求专业帮助", warning));
      return;
    }

    auto service = getInteractionService();
    auto result = service->createBoat(stoneId, userId, content);

    // 广播纸船更新事件
    {
      int boatCount = result["boat_count"].asInt();

      Json::Value broadcastMsg;
      broadcastMsg["stone_id"] = stoneId;
      broadcastMsg["boat_count"] = boatCount;
      broadcastMsg["boat_id"] = result["boat_id"].asString();
      broadcastMsg["triggered_by"] = userId;
      broadcastMsg["sender_id"] = userId;
      broadcastMsg["stone_owner_id"] =
          result.get("stone_owner_id", "").asString();
      const auto event =
          buildRealtimeEvent("boat_update", std::move(broadcastMsg));
      BroadcastWebSocketController::sendToRoom("stone:" + stoneId, event);
      BroadcastWebSocketController::broadcast(event);

      const auto stoneOwnerId = result.get("stone_owner_id", "").asString();
      if (!stoneOwnerId.empty() && stoneOwnerId != userId) {
        Json::Value notifyMsg;
        const auto notificationId =
            result.get("notification_id", "").asString();
        notifyMsg["notification_id"] = notificationId;
        notifyMsg["notification_type"] = "boat";
        notifyMsg["content"] = "有人给你的石头回了一封纸船";
        notifyMsg["stone_id"] = stoneId;
        notifyMsg["boat_id"] = result["boat_id"].asString();
        notifyMsg["related_id"] = result["boat_id"].asString();
        notifyMsg["related_type"] = "boat";
        notifyMsg["from_user_id"] = userId;
        notifyMsg["boat_count"] = boatCount;
        BroadcastWebSocketController::sendToUser(
            stoneOwnerId,
            buildRealtimeEvent("new_notification", std::move(notifyMsg)));
      }

      heartlake::utils::broadcastAdminRealtimeStatsUpdate("boat_update");
    }

    callback(ResponseUtil::success(result, "纸船发送成功"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in createBoat: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in createBoat: " << e.what();
    callback(ResponseUtil::internalError("纸船发送失败"));
  }
}

void InteractionController::getBoats(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &stoneId) {
  try {
    auto [page, pageSize] = safePagination(req);

    auto service = getInteractionService();
    auto result = service->getBoats(stoneId, page, pageSize);
    callback(ResponseUtil::success(result));

  } catch (const std::exception &e) {
    LOG_ERROR << "Error in getBoats: " << e.what();
    callback(ResponseUtil::internalError("获取纸船列表失败"));
  }
}

void InteractionController::deleteBoat(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &boatId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto service = getInteractionService();
    auto result = service->deleteBoat(boatId, userId);

    // 广播纸船删除事件
    {
      std::string stoneId = result["stone_id"].asString();
      int boatCount = result["boat_count"].asInt();

      Json::Value broadcastMsg;
      broadcastMsg["stone_id"] = stoneId;
      broadcastMsg["boat_id"] = boatId;
      broadcastMsg["boat_count"] = boatCount;
      broadcastMsg["triggered_by"] = userId;
      broadcastMsg["sender_id"] = userId;
      broadcastMsg["stone_owner_id"] =
          result.get("stone_owner_id", "").asString();
      const auto event =
          buildRealtimeEvent("boat_deleted", std::move(broadcastMsg));
      BroadcastWebSocketController::sendToRoom("stone:" + stoneId, event);
      BroadcastWebSocketController::broadcast(event);
      heartlake::utils::broadcastAdminRealtimeStatsUpdate("boat_deleted");
    }

    callback(ResponseUtil::success(Json::Value(), "删除纸船成功"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in deleteBoat: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in deleteBoat: " << e.what();
    callback(ResponseUtil::internalError("删除纸船失败"));
  }
}

void InteractionController::getMyBoats(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto [page, pageSize] = safePagination(req);

    auto service = getInteractionService();
    auto result = service->getMyBoats(userId, page, pageSize);

    callback(ResponseUtil::success(result));

  } catch (const std::exception &e) {
    LOG_ERROR << "Error in getMyBoats: " << e.what();
    callback(ResponseUtil::internalError("获取我的纸船失败"));
  }
}

// ==================== 通知相关 ====================

void InteractionController::getNotifications(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto [page, pageSize] = safePagination(req);

    auto service = getInteractionService();
    auto result = service->getNotifications(userId, page, pageSize);

    callback(ResponseUtil::success(result));

  } catch (const std::exception &e) {
    LOG_ERROR << "Error in getNotifications: " << e.what();
    callback(ResponseUtil::internalError("获取通知列表失败"));
  }
}

void InteractionController::getUnreadCount(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  // 兼容仍轮询角标的旧客户端。
  Json::Value response;
  response["unread_count"] = 0;
  callback(ResponseUtil::success(response));
}

// ==================== 连接相关 ====================

void InteractionController::createConnectionForStone(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &stoneId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto service = getInteractionService();
    auto result = service->createConnectionForStone(stoneId, userId);

    callback(ResponseUtil::success(result, "连接已就绪"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in createConnectionForStone: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in createConnectionForStone: " << e.what();
    callback(ResponseUtil::internalError("创建连接失败"));
  }
}

void InteractionController::createConnection(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto json = req->getJsonObject();
    if (!json) {
      callback(ResponseUtil::badRequest("请求体必须是JSON格式"));
      return;
    }

    std::string targetUserId = (*json).get("target_user_id", "").asString();
    if (targetUserId.empty()) {
      targetUserId = (*json).get("targetUserId", "").asString();
    }
    if (targetUserId.empty()) {
      targetUserId = (*json).get("user_id", "").asString();
    }
    if (targetUserId.empty()) {
      callback(ResponseUtil::badRequest("目标用户ID不能为空"));
      return;
    }

    auto service = getInteractionService();
    auto result = service->createConnection(targetUserId, userId);

    callback(ResponseUtil::success(result, "连接已就绪"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in createConnection: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in createConnection: " << e.what();
    callback(ResponseUtil::internalError("创建连接失败"));
  }
}

void InteractionController::upgradeConnectionToFriend(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &connectionId) {
  (void)connectionId;
  if (!Validator::getUserId(req)) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  callback(ResponseUtil::badRequest("当前关系模式不支持手动升级好友"));
}

void InteractionController::getConnectionMessages(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &connectionId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto [page, pageSize] = safePagination(req);
    if (pageSize > 50)
      pageSize = 50; // 消息列表限制更严格

    auto service = getInteractionService();
    auto result =
        service->getConnectionMessages(connectionId, userId, page, pageSize);

    callback(ResponseUtil::success(result));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in getConnectionMessages: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Error in getConnectionMessages: " << e.what();
    callback(ResponseUtil::internalError("获取消息列表失败"));
  }
}

void InteractionController::createConnectionMessage(
    const HttpRequestPtr &req,
    std::function<void(const HttpResponsePtr &)> &&callback,
    const std::string &connectionId) {
  auto userIdOpt = Validator::getUserId(req);
  if (!userIdOpt) {
    callback(ResponseUtil::unauthorized("未登录"));
    return;
  }
  auto userId = *userIdOpt;
  try {
    auto json = req->getJsonObject();
    if (!json) {
      callback(ResponseUtil::badRequest("请求体必须是JSON格式"));
      return;
    }

    if (!json->isMember("content")) {
      callback(ResponseUtil::badRequest("缺少content字段"));
      return;
    }

    std::string content = (*json)["content"].asString();
    if (content.empty()) {
      callback(ResponseUtil::badRequest("content不能为空"));
      return;
    }

    auto service = getInteractionService();
    auto result =
        service->createConnectionMessage(connectionId, userId, content);

    callback(ResponseUtil::success(result, "发送消息成功"));

  } catch (const std::runtime_error &e) {
    LOG_ERROR << "Error in createConnectionMessage: " << e.what();
    callback(ResponseUtil::error(400, e.what()));
  } catch (const std::exception &e) {
    LOG_ERROR << "Unexpected error in createConnectionMessage: " << e.what();
    callback(ResponseUtil::internalError("发送消息失败"));
  }
}
