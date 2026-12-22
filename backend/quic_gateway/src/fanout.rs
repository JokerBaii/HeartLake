use crate::{remove_connection, Connections, SessionMap};
use anyhow::{Context, Result};
use futures_util::StreamExt;
use quinn::Connection;
use serde::Deserialize;
use std::time::Duration;
use tracing::{info, warn};
/// Redis Pub/Sub 频道名，后端服务通过此频道发布实时事件
const REALTIME_CHANNEL: &str = "heartlake:realtime";

/// Redis 实时事件信封
///
/// 后端通过 Redis Pub/Sub 发布的每条消息都遵循此格式，
/// 网关根据 `scope` 决定消息的分发策略。
#[derive(Debug, Deserialize)]
struct RealtimeEnvelope {
    /// 分发范围：`"broadcast"` 全局广播 / `"user"` 定向推送 / `"room"` 房间广播
    scope: String,
    /// 目标标识：scope 为 `"user"` 时是 user_id，为 `"room"` 时是房间名
    #[serde(default)]
    target: String,
    /// 实际推送给客户端的消息体（透传，网关不解析内容）
    payload: String,
}

/// Redis Pub/Sub 消息扇出（带自动重连）
///
/// 持续订阅 Redis 频道，断线后按指数退避策略重连（2s → 4s → 8s → ... → 60s 封顶）。
/// 连接成功后重置退避计时器。这个函数永远不会正常返回，除非 Semaphore 被关闭。
pub(crate) async fn run_redis_fanout(redis_url: String, sessions: SessionMap) -> Result<()> {
    let mut backoff_secs = 2_u64;
    const MAX_BACKOFF: u64 = 60;
    loop {
        match run_redis_fanout_once(&redis_url, &sessions).await {
            Ok(()) => {
                warn!("redis fanout exited normally, reconnecting");
                // 正常退出说明连接曾经成功，重置退避
                backoff_secs = 2;
            }
            Err(e) => {
                warn!("redis fanout error: {e:#}, retrying in {backoff_secs}s");
            }
        }
        tokio::time::sleep(Duration::from_secs(backoff_secs)).await;
        backoff_secs = (backoff_secs * 2).min(MAX_BACKOFF);
    }
}

/// 单次 Redis Pub/Sub 订阅循环
///
/// 连接 Redis，订阅 [`REALTIME_CHANNEL`] 频道，逐条接收消息并调用
/// [`fanout_event`] 分发到对应的 QUIC 连接。连接断开时返回，由调用方负责重连。
async fn run_redis_fanout_once(redis_url: &str, sessions: &SessionMap) -> Result<()> {
    let client = redis::Client::open(redis_url).context("open redis client failed")?;
    let mut pubsub = client
        .get_async_pubsub()
        .await
        .context("create redis pubsub failed")?;
    pubsub
        .subscribe(REALTIME_CHANNEL)
        .await
        .context("subscribe realtime channel failed")?;
    info!("subscribed redis channel: {REALTIME_CHANNEL}");

    let mut stream = pubsub.on_message();
    while let Some(msg) = stream.next().await {
        let payload: String = msg.get_payload().context("redis payload decode failed")?;
        if let Err(e) = fanout_event(&payload, sessions).await {
            warn!("fanout event skipped: {e:#}");
        }
    }
    Ok(())
}

/// 将一条实时事件分发到目标 QUIC 连接
///
/// 根据 [`RealtimeEnvelope::scope`] 确定分发策略：
/// - `"broadcast"`：推送给所有在线连接
/// - `"user"`：推送给指定 user_id 的所有连接
/// - `"room"`：解析房间名提取相关用户，推送给这些用户的所有连接
///
/// 推送失败的连接会被标记为 stale 并从 SessionMap 中清除，
/// 避免后续事件继续尝试向已断开的连接发送数据。
async fn fanout_event(event_text: &str, sessions: &SessionMap) -> Result<()> {
    let envelope: RealtimeEnvelope =
        serde_json::from_str(event_text).context("invalid realtime envelope json")?;
    let targets = select_targets(&envelope, &*sessions.read().await);
    let payload = envelope.payload.as_bytes();
    let mut stale = Vec::new();
    for (uid, conn_id, conn) in targets {
        if let Err(e) = send_to_connection(&conn, payload).await {
            warn!("push to QUIC client failed uid={uid} conn={conn_id}: {e}");
            stale.push((uid, conn_id));
        }
    }

    // 批量清理推送失败的过期连接
    if !stale.is_empty() {
        let mut guard = sessions.write().await;
        for (uid, conn_id) in stale {
            remove_connection(&mut guard, &uid, conn_id);
        }
    }
    Ok(())
}

// 只在复制连接句柄时持有读锁，网络写入期间允许其他设备上下线。
fn select_targets<T: Clone>(
    event: &RealtimeEnvelope,
    sessions: &Connections<T>,
) -> Vec<(String, usize, T)> {
    let users = match event.scope.as_str() {
        "broadcast" => sessions.keys().map(String::as_str).collect(),
        "user" => vec![event.target.as_str()],
        "room" => users_from_room(&event.target),
        _ => return Vec::new(),
    };
    let mut targets = Vec::new();
    for uid in users {
        if let Some(devices) = sessions.get(uid) {
            targets.extend(
                devices
                    .iter()
                    .map(|(&id, conn)| (uid.to_owned(), id, conn.clone())),
            );
        }
    }
    targets
}

/// 从房间名解析出关联的用户 ID 列表
///
/// 房间命名约定：
/// - `private:<uid1>_<uid2>`：私聊房间，返回两个用户 ID
/// - `user:<uid>`：用户专属频道，返回单个用户 ID
/// - 其他格式：返回空列表（不推送）
fn users_from_room(room: &str) -> Vec<&str> {
    if let Some(uid) = room
        .strip_prefix("user:")
        .filter(|uid| !uid.trim().is_empty())
    {
        return vec![uid];
    }
    if let Some(pair) = room.strip_prefix("private:") {
        let mut ids = pair.split('_');
        if let (Some(a), Some(b), None) = (ids.next(), ids.next(), ids.next()) {
            if !a.trim().is_empty() && !b.trim().is_empty() {
                return if a == b { vec![a] } else { vec![a, b] };
            }
        }
    }
    Vec::new()
}

/// 通过 QUIC 单向流向客户端推送一条消息
///
/// 打开一个新的单向流，写入完整 payload 后立即 finish。
/// 每条消息独占一个流，利用 QUIC 的多路复用避免队头阻塞。
async fn send_to_connection(conn: &Connection, payload: &[u8]) -> Result<()> {
    let mut stream = conn.open_uni().await.context("open uni stream failed")?;
    stream
        .write_all(payload)
        .await
        .context("write stream failed")?;
    stream.finish()?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn room_members_are_unique() {
        assert_eq!(users_from_room("private:a_b"), vec!["a", "b"]);
        assert_eq!(users_from_room("private:a_a"), vec!["a"]);
        assert_eq!(users_from_room("user:a_b"), vec!["a_b"]);
        for room in ["public:a", "private:a_", "private:a_b_c", "user: "] {
            assert!(users_from_room(room).is_empty());
        }
    }

    #[test]
    fn routing_and_cleanup_preserve_other_devices() {
        let mut sessions = Connections::from([
            ("a".into(), [(1, 1), (2, 2)].into()),
            ("b".into(), [(3, 3)].into()),
        ]);
        let event = |scope: &str, target: &str| RealtimeEnvelope {
            scope: scope.into(),
            target: target.into(),
            payload: String::new(),
        };
        assert_eq!(select_targets(&event("user", "a"), &sessions).len(), 2);
        assert_eq!(select_targets(&event("broadcast", ""), &sessions).len(), 3);
        assert_eq!(
            select_targets(&event("room", "private:a_b"), &sessions).len(),
            3
        );
        assert!(select_targets(&event("unknown", "a"), &sessions).is_empty());
        remove_connection(&mut sessions, "a", 1);
        assert_eq!(sessions["a"].len(), 1);
        remove_connection(&mut sessions, "a", 2);
        assert!(!sessions.contains_key("a"));
        assert_eq!(sessions.len(), 1);
    }
}
