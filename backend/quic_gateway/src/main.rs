//! @file main.rs
//! @brief HeartLake QUIC 网关入口
//! @details 基于 quinn + tokio 实现的 QUIC 实时通信网关，负责 TLS 终结、
//!          PASETO v4 token 认证和 Redis Pub/Sub 消息扇出。
//!          客户端通过 QUIC 双向流完成认证后，网关通过单向流推送实时事件。
//!          支持 broadcast（全局广播）、user（定向推送）、room（房间广播）三种消息分发模式。
//!
//! 核心流程：
//!   1. 启动 QUIC endpoint，加载 TLS 证书（生产环境）或自签名证书（开发环境）
//!   2. 后台 task 订阅 Redis `heartlake:realtime` 频道，接收后端发来的实时事件
//!   3. 主循环 accept 新连接 → 认证 → 注册到 SessionMap → 等待连接关闭
//!   4. Redis 收到事件后，根据 scope 查找目标连接，通过 QUIC 单向流推送
//!
//! 环境变量：
//!   - `QUIC_GATEWAY_BIND`：监听地址，默认 `0.0.0.0:8443`
//!   - `QUIC_GATEWAY_LOG`：日志过滤器，默认 `info,quinn=warn,hyper=warn`
//!   - `QUIC_TLS_CERT` / `QUIC_TLS_KEY`：TLS 证书和私钥文件路径
//!   - `QUIC_MAX_CONNECTIONS`：最大并发连接数，默认 1000
//!   - `PASETO_KEY`：PASETO v4.local 对称密钥（base64 或原始字节）
//!   - `REDIS_URL` 或 `REDIS_HOST` + `REDIS_PORT` + `REDIS_PASSWORD`：Redis 连接信息
//!
//! @author HeartLake Dev Team
//! @date 2025

use anyhow::{anyhow, Context, Result};
use base64::{engine::general_purpose::URL_SAFE_NO_PAD, Engine as _};
use chacha20poly1305::{aead::Aead, KeyInit};
use chrono::{NaiveDateTime, Utc};
mod fanout;
mod transport;
use fanout::run_redis_fanout;
use quinn::Connection;
use transport::start_quic_server;

use serde::Deserialize;
use std::collections::HashMap;
use std::net::SocketAddr;
use std::sync::Arc;

use tokio::sync::{RwLock, Semaphore};
use tracing::{error, info, warn};

/// 在线会话表：user_id -> { connection_stable_id -> Connection }
///
/// 同一用户可能有多个 QUIC 连接（多设备登录），所以内层用 HashMap 按连接 ID 区分。
/// 外层用 `RwLock` 保护，读多写少场景下性能优于 Mutex。
type Connections<T> = HashMap<String, HashMap<usize, T>>;
type SessionMap = Arc<RwLock<Connections<Connection>>>;

fn remove_connection<T>(sessions: &mut Connections<T>, uid: &str, id: usize) {
    if let Some(devices) = sessions.get_mut(uid) {
        devices.remove(&id);
        if devices.is_empty() {
            sessions.remove(uid);
        }
    }
}

/// 客户端认证数据包
///
/// 连接建立后，客户端必须在第一个双向流中发送此 JSON 包完成身份验证。
/// `type` 字段必须为 `"auth"`，`token` 为 PASETO v4.local 格式的访问令牌。
#[derive(Debug, Deserialize)]
struct AuthPacket {
    /// 包类型，必须为 `"auth"`，缺省为空字符串（会被拒绝）
    #[serde(default)]
    r#type: String,
    /// PASETO v4.local 格式的访问令牌
    token: String,
}

/// PASETO token 解密后的载荷
///
/// 仅提取认证所需的最小字段集，其余字段忽略。
#[derive(Debug, Deserialize)]
struct PasetoPayload {
    /// 用户 ID（subject）
    sub: String,
    /// 过期时间，格式 `%Y-%m-%dT%H:%M:%SZ`
    exp: String,
}

/// 网关主入口
///
/// 初始化日志、加载配置、启动 QUIC endpoint 和 Redis 订阅，
/// 然后进入主循环持续接受新连接。每个连接在独立的 tokio task 中处理，
/// 通过 Semaphore 控制并发上限，避免资源耗尽。
#[tokio::main]
async fn main() -> Result<()> {
    tracing_subscriber::fmt()
        .with_env_filter(
            std::env::var("QUIC_GATEWAY_LOG")
                .unwrap_or_else(|_| "info,quinn=warn,hyper=warn".to_string()),
        )
        .init();

    let bind = std::env::var("QUIC_GATEWAY_BIND").unwrap_or_else(|_| "0.0.0.0:8443".to_string());
    let bind_addr: SocketAddr = bind
        .parse()
        .with_context(|| format!("invalid QUIC_GATEWAY_BIND: {bind}"))?;

    let paseto_key = read_paseto_key()?;
    let redis_url = build_redis_url();
    let sessions: SessionMap = Arc::new(RwLock::new(HashMap::new()));

    let endpoint = start_quic_server(bind_addr)?;
    info!("QUIC gateway listening on {bind_addr}");

    // 最大并发连接数限制，防止资源耗尽
    let max_conns: usize = std::env::var("QUIC_MAX_CONNECTIONS")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(1000);
    let conn_semaphore = Arc::new(Semaphore::new(max_conns));

    {
        let sessions = sessions.clone();
        let redis_url = redis_url.clone();
        tokio::spawn(async move {
            if let Err(e) = run_redis_fanout(redis_url, sessions).await {
                error!("redis fanout stopped: {e:#}");
            }
        });
    }

    while let Some(connecting) = endpoint.accept().await {
        let sessions = sessions.clone();
        let sem = conn_semaphore.clone();
        tokio::spawn(async move {
            // 获取许可，连接结束时自动释放
            let _permit = match sem.acquire_owned().await {
                Ok(p) => p,
                Err(_) => {
                    warn!("connection semaphore closed, rejecting");
                    return;
                }
            };
            match connecting.await {
                Ok(conn) => {
                    if let Err(e) = handle_connection(conn, sessions, paseto_key).await {
                        warn!("connection handler error: {e:#}");
                    }
                }
                Err(e) => warn!("incoming QUIC handshake failed: {e}"),
            }
        });
    }

    Ok(())
}

/// 读取 PASETO 对称密钥
///
/// 从环境变量 `PASETO_KEY` 读取密钥材料，支持两种格式：
/// - Base64 编码（Standard 或 URL-safe no-pad）：自动解码
/// - 原始字符串：直接取 UTF-8 字节
///
/// 密钥长度必须 >= 32 字节，取前 32 字节作为 ChaCha20-Poly1305 的对称密钥。
fn read_paseto_key() -> Result<[u8; 32]> {
    let key =
        std::env::var("PASETO_KEY").context("PASETO_KEY is required for QUIC gateway auth")?;
    // 优先尝试 base64 解码，失败则当作原始字节
    let decoded = base64::engine::general_purpose::STANDARD
        .decode(&key)
        .or_else(|_| URL_SAFE_NO_PAD.decode(&key))
        .unwrap_or_else(|_| key.into_bytes());
    if decoded.len() < 32 {
        return Err(anyhow!(
            "PASETO_KEY too short: got {} bytes, need at least 32",
            decoded.len()
        ));
    }
    let mut out = [0_u8; 32];
    out.copy_from_slice(&decoded[..32]);
    Ok(out)
}

/// 构建 Redis 连接 URL
///
/// 优先使用 `REDIS_URL` 环境变量；若未设置，则从 `REDIS_HOST`、`REDIS_PORT`、
/// `REDIS_PASSWORD` 拼接。默认连接 `127.0.0.1:6379`，无密码。
fn build_redis_url() -> String {
    if let Ok(url) = std::env::var("REDIS_URL") {
        if !url.trim().is_empty() {
            return url;
        }
    }
    let host = std::env::var("REDIS_HOST").unwrap_or_else(|_| "127.0.0.1".to_string());
    let port = std::env::var("REDIS_PORT").unwrap_or_else(|_| "6379".to_string());
    let password = std::env::var("REDIS_PASSWORD").unwrap_or_default();
    if password.is_empty() {
        format!("redis://{host}:{port}/")
    } else {
        format!("redis://:{password}@{host}:{port}/")
    }
}

/// 处理单个 QUIC 连接的完整生命周期
///
/// 流程：
///   1. 等待客户端打开第一个双向流，读取 [`AuthPacket`]
///   2. 验证 PASETO token，提取 user_id
///   3. 回复 `auth_ok` 并将连接注册到 [`SessionMap`]
///   4. 阻塞等待连接关闭（期间 Redis fanout 会通过单向流推送消息）
///   5. 连接关闭后从 SessionMap 中移除，释放资源
///
/// 认证数据包大小限制为 8KB，防止恶意客户端发送超大包。
async fn handle_connection(
    conn: Connection,
    sessions: SessionMap,
    paseto_key: [u8; 32],
) -> Result<()> {
    let conn_id = conn.stable_id();
    let remote = conn.remote_address();
    info!("new QUIC connection id={conn_id} from {remote}");

    let (mut send, mut recv) = conn.accept_bi().await.context("auth bi-stream required")?;
    let auth_bytes = recv
        .read_to_end(8 * 1024)
        .await
        .context("read auth packet failed")?;
    let auth_text = String::from_utf8(auth_bytes).context("auth packet must be UTF-8")?;
    let packet: AuthPacket =
        serde_json::from_str(&auth_text).context("invalid auth packet json")?;
    if packet.r#type != "auth" {
        send_error(&mut send, "first packet must be auth").await?;
        return Err(anyhow!("invalid first packet type"));
    }

    let user_id = verify_paseto_token(&packet.token, paseto_key)?;
    let ok = serde_json::json!({
        "type": "auth_ok",
        "user_id": user_id,
        "transport": "quic"
    });
    send.write_all(ok.to_string().as_bytes()).await?;
    send.finish()?;

    // 认证应答写入成功后才注册，避免失败路径遗留连接。
    sessions
        .write()
        .await
        .entry(user_id.clone())
        .or_default()
        .insert(conn_id, conn.clone());
    conn.closed().await;
    remove_connection(&mut *sessions.write().await, &user_id, conn_id);
    info!("QUIC connection closed id={conn_id}");
    Ok(())
}

/// 向客户端发送认证错误响应
///
/// 通过双向流的发送端写入 JSON 格式的错误消息，然后关闭流。
async fn send_error(send: &mut quinn::SendStream, message: &str) -> Result<()> {
    let err = serde_json::json!({
        "type": "auth_error",
        "message": message
    });
    send.write_all(err.to_string().as_bytes()).await?;
    send.finish()?;
    Ok(())
}

/// 验证 PASETO v4.local token 并提取用户 ID
///
/// 手动实现 PASETO v4.local 解密流程（未依赖完整的 paseto 库）：
///   1. 校验 `v4.local.` 前缀
///   2. Base64url 解码 token body
///   3. 前 12 字节为 nonce，其余为 ChaCha20-Poly1305 密文 + tag
///   4. 解密后解析 JSON 载荷，校验过期时间和 user_id 非空
///
/// 返回 token 中的 `sub` 字段（即 user_id）。
fn verify_paseto_token(token: &str, key_material: [u8; 32]) -> Result<String> {
    const HEADER: &str = "v4.local.";
    if !token.starts_with(HEADER) {
        return Err(anyhow!("invalid token header"));
    }
    let raw = URL_SAFE_NO_PAD
        .decode(&token[HEADER.len()..])
        .context("invalid base64url token body")?;
    // nonce 12 字节 + 至少 16 字节的 Poly1305 tag
    if raw.len() < 12 + 16 {
        return Err(anyhow!("token body too short"));
    }

    let nonce = chacha20poly1305::Nonce::from_slice(&raw[..12]);
    let cipher = chacha20poly1305::ChaCha20Poly1305::new((&key_material).into());
    let plaintext = cipher
        .decrypt(nonce, &raw[12..])
        .map_err(|_| anyhow!("token decrypt failed"))?;

    let payload: PasetoPayload =
        serde_json::from_slice(&plaintext).context("token payload json invalid")?;
    let exp = NaiveDateTime::parse_from_str(&payload.exp, "%Y-%m-%dT%H:%M:%SZ")
        .context("token exp parse failed")?;
    let exp_utc = exp.and_utc();
    if Utc::now() > exp_utc {
        return Err(anyhow!("token expired"));
    }
    if payload.sub.trim().is_empty() {
        return Err(anyhow!("empty user id in token"));
    }

    Ok(payload.sub)
}
