import 'package:flutter/services.dart';

class VoiceClip {
  final Uint8List bytes;
  final int seconds;
  const VoiceClip(this.bytes, this.seconds);
}

/// Android 的完成回调返回实际录音字节和媒体时长，播放在结束或停止后才完成。
class VoiceService {
  static const _channel = MethodChannel('heartlake/voice');

  Future<void> start() => _channel.invokeMethod<void>('start');
  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  Future<VoiceClip> finish() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('finish');
    final bytes = result?['bytes'];
    final ms = result?['durationMs'];
    if (ms is! int || ms < 500 || bytes is! Uint8List || bytes.isEmpty) {
      throw const FormatException('录音无效或时间太短');
    }
    return VoiceClip(bytes, (ms / 1000).ceil().clamp(1, 60));
  }

  Future<void> play(String url, String apiBaseUrl) async {
    final uri = Uri.tryParse(url);
    final api = Uri.parse(apiBaseUrl);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.origin != api.origin ||
        !uri.path.startsWith('${api.path}/media/audio/')) {
      throw const FormatException('语音地址无效');
    }
    await _channel.invokeMethod<void>('play', url);
  }
}
