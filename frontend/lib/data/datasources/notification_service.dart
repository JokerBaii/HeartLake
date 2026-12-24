import 'base_service.dart';
import '../../utils/input_validator.dart';
import 'social_payload_normalizer.dart';

abstract class NotificationDataSource {
  Future<Map<String, dynamic>> getNotifications(
      {int page = 1, int pageSize = 20});
}

/// 通知服务，负责通知列表查询
///
/// 兼容后端多种返回格式：纯数组和带 notifications/items/list 键的对象。
class NotificationService extends BaseService
    implements NotificationDataSource {
  @override
  String get serviceName => 'NotificationService';

  /// 分页获取通知列表
  @override
  Future<Map<String, dynamic>> getNotifications(
      {int page = 1, int pageSize = 20}) async {
    InputValidator.requirePage(page);
    InputValidator.requirePageSize(pageSize);
    final response = await get('/notifications', queryParameters: {
      'page': page,
      'page_size': pageSize,
    });
    if (!response.success) return toMap(response);

    final items = extractNormalizedList(
      response.data,
      itemNormalizer: normalizeNotificationPayload,
      listKeys: const ['notifications'],
    );
    final pagination =
        extractPaginationPayload(response.data, itemCount: items.length);
    if (pagination['_has_explicit_total'] != true &&
        pagination['_has_explicit_has_more'] != true) {
      throw StateError('通知列表响应缺少 total/has_more');
    }
    return {
      ...toMap(response),
      ...buildCollectionEnvelope(
        response.data,
        primaryKey: 'notifications',
        items: items,
      ),
    };
  }
}
