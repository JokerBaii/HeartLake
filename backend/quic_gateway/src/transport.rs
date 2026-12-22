use anyhow::{anyhow, Context, Result};
use quinn::{Endpoint, ServerConfig};
use rustls::pki_types::{CertificateDer, PrivateKeyDer, PrivatePkcs8KeyDer};
use std::{net::SocketAddr, sync::Arc, time::Duration};
use tracing::{info, warn};

/// 创建并启动 QUIC server endpoint
///
/// 绑定指定地址，使用 [`build_server_config`] 生成的 TLS + 传输层配置。
pub(crate) fn start_quic_server(bind_addr: SocketAddr) -> Result<Endpoint> {
    let server_config = build_server_config()?;
    let endpoint = Endpoint::server(server_config, bind_addr)?;
    Ok(endpoint)
}

/// 构建 QUIC server 的 TLS 和传输层配置
///
/// 传输层参数：
/// - 单向流并发上限 32，双向流并发上限 64（防止恶意客户端开大量流耗尽资源）
/// - keep-alive 间隔 20s（维持 NAT 映射，避免连接被中间设备丢弃）
/// - 空闲超时 120s（超时后自动断开，释放服务端资源）
fn build_server_config() -> Result<ServerConfig> {
    let (cert_der, key_der) = load_tls_identity()?;

    let mut server_config = ServerConfig::with_single_cert(vec![cert_der], key_der)?;
    let mut transport_config = quinn::TransportConfig::default();
    // 限制单向流并发数，防止资源耗尽攻击
    transport_config.max_concurrent_uni_streams(32_u32.into());
    transport_config.max_concurrent_bidi_streams(64_u32.into());
    transport_config.keep_alive_interval(Some(Duration::from_secs(20)));
    transport_config.max_idle_timeout(Some(Duration::from_secs(120).try_into()?));
    server_config.transport_config(Arc::new(transport_config));
    Ok(server_config)
}

/// 加载 TLS 证书和私钥
///
/// 优先从 `QUIC_TLS_CERT` / `QUIC_TLS_KEY` 环境变量指定的 PEM 文件读取，
/// 若未配置则回退到 rcgen 生成的自签名证书（仅适用于开发环境）。
///
/// 生产部署时务必配置正式证书，自签名证书会导致客户端验证失败。
fn load_tls_identity() -> Result<(CertificateDer<'static>, PrivateKeyDer<'static>)> {
    let cert_path = std::env::var("QUIC_TLS_CERT").ok();
    let key_path = std::env::var("QUIC_TLS_KEY").ok();

    if let (Some(cp), Some(kp)) = (cert_path, key_path) {
        let cert_pem =
            std::fs::read(&cp).with_context(|| format!("failed to read TLS cert from {cp}"))?;
        let key_pem =
            std::fs::read(&kp).with_context(|| format!("failed to read TLS key from {kp}"))?;

        let cert = rustls_pemfile::certs(&mut &cert_pem[..])
            .next()
            .ok_or_else(|| anyhow!("no certificate found in {cp}"))?
            .context("failed to parse certificate PEM")?;
        let key = rustls_pemfile::private_key(&mut &key_pem[..])
            .context("failed to parse private key PEM")?
            .ok_or_else(|| anyhow!("no private key found in {kp}"))?;

        info!("loaded TLS identity from {cp} / {kp}");
        return Ok((cert, key));
    }

    warn!("QUIC_TLS_CERT / QUIC_TLS_KEY not set — using self-signed certificate (dev only)");
    let self_signed =
        rcgen::generate_simple_self_signed(vec!["localhost".to_string(), "127.0.0.1".to_string()])?;
    let cert_der = CertificateDer::from(self_signed.cert.der().to_vec());
    let key_der = PrivateKeyDer::Pkcs8(PrivatePkcs8KeyDer::from(
        self_signed.key_pair.serialize_der(),
    ));
    Ok((cert_der, key_der))
}
