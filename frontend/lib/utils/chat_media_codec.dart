// 聊天富媒体消息编解码器
//
// 在不破坏既有 friend_messages 文本协议与 XSS 过滤的前提下，
// 将图片（含自然宽高）、视频、语音消息无损编码进消息内容并在客户端解析渲染。

enum ChatMediaType {
  text,
  image,
  video,
  voice,
}

class ChatMediaPayload {
  final ChatMediaType type;
  final String text;
  final String? url;
  final String? fileName;
  final int durationSeconds;
  final int? width;
  final int? height;

  const ChatMediaPayload({
    required this.type,
    this.text = '',
    this.url,
    this.fileName,
    this.durationSeconds = 0,
    this.width,
    this.height,
  });

  bool get isMedia => type != ChatMediaType.text;

  bool get hasDimensions =>
      width != null && height != null && width! > 0 && height! > 0;

  double? get aspectRatio => hasDimensions ? width! / height! : null;

  String get formattedDuration {
    final safe = durationSeconds < 0 ? 0 : durationSeconds;
    final mins = safe ~/ 60;
    final secs = safe % 60;
    if (mins > 0) {
      return '$mins:${secs.toString().padLeft(2, '0')}';
    }
    return '${safe}s';
  }
}

class ChatMediaCodec {
  ChatMediaCodec._();

  static const String _prefix = '[[HL_MEDIA:';
  static const String _suffix = ']]';

  /// 将富媒体消息编码为安全字符串（兼容 InputValidator.sanitizeText 及旧 4 段协议）
  static String encode({
    required ChatMediaType type,
    required String url,
    String? fileName,
    int durationSeconds = 0,
    int? width,
    int? height,
  }) {
    if (type == ChatMediaType.text) return url;
    final safeType = type.name;
    final encodedUrl = Uri.encodeComponent(url.trim());
    final encodedName = Uri.encodeComponent((fileName ?? '').trim());
    final safeDuration = durationSeconds < 0 ? 0 : durationSeconds;
    if (width != null && height != null && width > 0 && height > 0) {
      return '$_prefix$safeType|$encodedUrl|$encodedName|$safeDuration|$width|$height$_suffix';
    }
    return '$_prefix$safeType|$encodedUrl|$encodedName|$safeDuration$_suffix';
  }

  /// 解析消息内容；普通文本原样返回为 ChatMediaType.text
  static ChatMediaPayload decode(String rawContent) {
    final trimmed = rawContent.trim();
    if (!trimmed.startsWith(_prefix) || !trimmed.endsWith(_suffix)) {
      return ChatMediaPayload(type: ChatMediaType.text, text: rawContent);
    }

    final body = trimmed.substring(
      _prefix.length,
      trimmed.length - _suffix.length,
    );
    final parts = body.split('|');
    if (parts.length < 2) {
      return ChatMediaPayload(type: ChatMediaType.text, text: rawContent);
    }

    final type = _parseType(parts[0]);
    if (type == ChatMediaType.text) {
      return ChatMediaPayload(type: ChatMediaType.text, text: rawContent);
    }

    String decodedUrl;
    String decodedName;
    try {
      decodedUrl = Uri.decodeComponent(parts[1]).trim();
      decodedName =
          parts.length >= 3 ? Uri.decodeComponent(parts[2]).trim() : '';
    } catch (_) {
      return ChatMediaPayload(type: ChatMediaType.text, text: rawContent);
    }

    if (decodedUrl.isEmpty) {
      return ChatMediaPayload(type: ChatMediaType.text, text: rawContent);
    }

    final duration = parts.length >= 4 ? (int.tryParse(parts[3]) ?? 0) : 0;
    final width = parts.length >= 6 ? int.tryParse(parts[4]) : null;
    final height = parts.length >= 6 ? int.tryParse(parts[5]) : null;
    final validDims =
        width != null && height != null && width > 0 && height > 0;
    return ChatMediaPayload(
      type: type,
      url: decodedUrl,
      fileName: decodedName.isEmpty ? null : decodedName,
      durationSeconds: duration < 0 ? 0 : duration,
      width: validDims ? width : null,
      height: validDims ? height : null,
    );
  }

  /// 统一解析好友消息 Map：优先解码 content 中的富媒体标记，
  /// 若为纯后端附件消息（仅携带 media_url / message_type），自动回退为富媒体载荷。
  static ChatMediaPayload decodeMessage(Map<String, dynamic> message) {
    final rawContent = message['content']?.toString() ?? '';
    final decoded = decode(rawContent);
    if (decoded.isMedia) return decoded;

    final mediaUrl = message['media_url']?.toString().trim() ??
        message['mediaUrl']?.toString().trim() ??
        '';
    final rawType = message['message_type']?.toString().trim() ??
        message['media_type']?.toString().trim() ??
        '';
    final parsedType = _parseType(rawType);
    if (mediaUrl.isNotEmpty && parsedType != ChatMediaType.text) {
      final segments = Uri.tryParse(mediaUrl)?.pathSegments ?? const <String>[];
      final fallbackName = segments.isNotEmpty ? segments.last : null;
      final duration = (message['duration_seconds'] as num?)?.toInt() ?? 0;
      final width = (message['width'] as num?)?.toInt();
      final height = (message['height'] as num?)?.toInt();
      return ChatMediaPayload(
        type: parsedType,
        url: mediaUrl,
        fileName: message['file_name']?.toString() ?? fallbackName,
        durationSeconds: duration < 0 ? 0 : duration,
        width: width,
        height: height,
      );
    }

    return decoded;
  }

  /// 用于会话列表、通知等位置展示简短摘要
  static String previewText(String rawContent) {
    final parsed = decode(rawContent);
    switch (parsed.type) {
      case ChatMediaType.text:
        return parsed.text;
      case ChatMediaType.image:
        return '[图片]';
      case ChatMediaType.video:
        return parsed.durationSeconds > 0
            ? '[视频 ${parsed.formattedDuration}]'
            : '[视频]';
      case ChatMediaType.voice:
        return parsed.durationSeconds > 0
            ? '[语音 ${parsed.durationSeconds}"]'
            : '[语音消息]';
    }
  }

  static ChatMediaType _parseType(String raw) {
    switch (raw.toLowerCase()) {
      case 'image':
        return ChatMediaType.image;
      case 'video':
        return ChatMediaType.video;
      case 'voice':
      case 'audio':
        return ChatMediaType.voice;
      default:
        return ChatMediaType.text;
    }
  }
}
