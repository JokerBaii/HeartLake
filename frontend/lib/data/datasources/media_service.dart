// 媒体上传服务
//
// 对接后端 POST /api/media/upload，支持图片、视频与语音文件上传，
// 并返回标准化后的可访问地址与元信息。

import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../utils/app_config.dart';
import '../../utils/input_validator.dart';
import 'base_service.dart';

class UploadedMediaResult {
  final String url;
  final String relativeUrl;
  final String filename;
  final String originalName;
  final String category;
  final String mediaType;
  final int sizeBytes;

  const UploadedMediaResult({
    required this.url,
    required this.relativeUrl,
    required this.filename,
    required this.originalName,
    required this.category,
    required this.mediaType,
    required this.sizeBytes,
  });
}

class MediaService extends BaseService {
  @override
  String get serviceName => 'MediaService';

  static const List<String> imageExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
    'gif',
  ];
  static const List<String> videoExtensions = ['mp4'];
  static const List<String> audioExtensions = ['wav', 'mp3', 'aac', 'm4a'];

  /// 上传本地文件路径（图片/视频/音频）
  Future<Map<String, dynamic>> uploadFilePath({
    required String filePath,
    required String fileName,
    required List<String> allowedExtensions,
    int maxMB = 20,
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      InputValidator.validateFileType(fileName, allowedExtensions);
      final multipart = await MultipartFile.fromFile(
        filePath,
        filename: fileName,
      );
      InputValidator.validateFileSize(multipart.length, maxMB: maxMB);
      return _uploadMultipart(
        multipart: multipart,
        fallbackName: fileName,
        onProgress: onProgress,
      );
    } on ValidationException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': '媒体读取失败，请重试'};
    }
  }

  /// 上传内存字节（例如录制的 WAV 语音或 Web 端图片字节）
  Future<Map<String, dynamic>> uploadBytes({
    required Uint8List bytes,
    required String fileName,
    required List<String> allowedExtensions,
    int maxMB = 20,
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      InputValidator.validateFileType(fileName, allowedExtensions);
      InputValidator.validateFileSize(bytes.length, maxMB: maxMB);
      final multipart = MultipartFile.fromBytes(
        bytes,
        filename: fileName,
      );
      return _uploadMultipart(
        multipart: multipart,
        fallbackName: fileName,
        onProgress: onProgress,
      );
    } on ValidationException catch (e) {
      return {'success': false, 'message': e.message};
    } catch (e) {
      return {'success': false, 'message': '媒体上传失败，请重试'};
    }
  }

  Future<Map<String, dynamic>> _uploadMultipart({
    required MultipartFile multipart,
    required String fallbackName,
    void Function(int sent, int total)? onProgress,
  }) async {
    try {
      final response = await client.upload(
        '/media/upload',
        data: FormData.fromMap({'file': multipart}),
        onSendProgress: onProgress,
      );
      final raw = response.data;
      if (raw is! Map) {
        return {'success': false, 'message': '上传响应格式异常'};
      }
      final body = Map<String, dynamic>.from(raw);
      final code = body['code'];
      if (code != null && code != 0 && code != 200) {
        return {
          'success': false,
          'message': body['message']?.toString() ?? '上传失败',
        };
      }
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : body;

      final rawUrl = data['url']?.toString().trim() ?? '';
      final relativeUrl = data['relative_url']?.toString().trim() ?? '';
      final resolvedUrl = resolveMediaUrl(
        rawUrl.isNotEmpty ? rawUrl : relativeUrl,
      );
      if (resolvedUrl.isEmpty) {
        return {'success': false, 'message': '服务器未返回媒体地址'};
      }

      final result = UploadedMediaResult(
        url: resolvedUrl,
        relativeUrl: relativeUrl,
        filename: data['filename']?.toString() ?? fallbackName,
        originalName: data['original_name']?.toString() ?? fallbackName,
        category: data['category']?.toString() ?? '',
        mediaType: data['media_type']?.toString() ?? '',
        sizeBytes: (data['size_bytes'] as num?)?.toInt() ?? 0,
      );

      return {
        'success': true,
        'media': result,
        'url': resolvedUrl,
        'data': data,
      };
    } on DioException catch (e) {
      final serverMessage = e.response?.data is Map
          ? (e.response!.data as Map)['message']?.toString()
          : null;
      return {
        'success': false,
        'message': serverMessage ?? '媒体上传失败，请检查网络',
      };
    } catch (e) {
      return {'success': false, 'message': '媒体上传失败'};
    }
  }

  /// 将后端返回的相对路径补全为完整可访问地址
  static String resolveMediaUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:')) {
      return trimmed;
    }
    final apiBase = appConfig.apiBaseUrl.replaceAll(RegExp(r'/+$'), '');
    final origin = apiBase.replaceAll(RegExp(r'/api$'), '');
    if (trimmed.startsWith('/api/')) {
      return '$origin$trimmed';
    }
    if (trimmed.startsWith('/')) {
      return Uri.parse(apiBase).resolve(trimmed).toString();
    }
    return '$apiBase/$trimmed';
  }
}
