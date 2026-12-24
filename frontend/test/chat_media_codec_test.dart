import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/media_service.dart';
import 'package:heart_lake/utils/chat_media_codec.dart';
import 'package:heart_lake/utils/input_validator.dart';

void main() {
  group('ChatMediaCodec', () {
    test('round-trips image, video, and voice payloads cleanly', () {
      final imageEncoded = ChatMediaCodec.encode(
        type: ChatMediaType.image,
        url: 'https://example.com/api/media/images/sunset.jpg?v=1&ok=true',
        fileName: 'sunset lake.jpg',
      );
      expect(InputValidator.sanitizeText(imageEncoded), imageEncoded);
      final imageDecoded = ChatMediaCodec.decode(imageEncoded);
      expect(imageDecoded.type, ChatMediaType.image);
      expect(
        imageDecoded.url,
        'https://example.com/api/media/images/sunset.jpg?v=1&ok=true',
      );
      expect(imageDecoded.fileName, 'sunset lake.jpg');
      expect(ChatMediaCodec.previewText(imageEncoded), '[图片]');

      final videoEncoded = ChatMediaCodec.encode(
        type: ChatMediaType.video,
        url: 'https://example.com/api/media/video/clip.mp4',
        fileName: 'lake.mp4',
        durationSeconds: 18,
      );
      final videoDecoded = ChatMediaCodec.decode(videoEncoded);
      expect(videoDecoded.type, ChatMediaType.video);
      expect(videoDecoded.durationSeconds, 18);
      expect(ChatMediaCodec.previewText(videoEncoded), '[视频 18s]');

      final voiceEncoded = ChatMediaCodec.encode(
        type: ChatMediaType.voice,
        url: 'https://example.com/api/media/audio/voice_1.wav',
        fileName: 'voice_1.wav',
        durationSeconds: 7,
      );
      final voiceDecoded = ChatMediaCodec.decode(voiceEncoded);
      expect(voiceDecoded.type, ChatMediaType.voice);
      expect(voiceDecoded.durationSeconds, 7);
      expect(ChatMediaCodec.previewText(voiceEncoded), '[语音 7"]');
    });

    test('treats plain text and malformed payloads as text', () {
      final plain = ChatMediaCodec.decode('今晚的湖面很平静');
      expect(plain.type, ChatMediaType.text);
      expect(plain.text, '今晚的湖面很平静');
      expect(ChatMediaCodec.previewText('今晚的湖面很平静'), '今晚的湖面很平静');

      final malformed = ChatMediaCodec.decode('[[HL_MEDIA:unknown|abc]]');
      expect(malformed.type, ChatMediaType.text);
    });

    test('Android AAC 录音可以按 m4a 附件上传', () {
      expect(MediaService.audioExtensions, contains('m4a'));
    });

    test('falls back to backend media_url and message_type when content is empty', () {
      final decoded = ChatMediaCodec.decodeMessage({
        'content': '',
        'message_type': 'audio',
        'media_url': '/heartlake/api/media/audio/clip_123.m4a',
      });
      expect(decoded.type, ChatMediaType.voice);
      expect(decoded.url, '/heartlake/api/media/audio/clip_123.m4a');
      expect(decoded.fileName, 'clip_123.m4a');
    });
  });
}
