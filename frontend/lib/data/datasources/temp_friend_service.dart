import 'base_service.dart';
import '../../utils/input_validator.dart';
import 'social_payload_normalizer.dart';

abstract class TempFriendDataSource {
  Future<Map<String, dynamic>> getMyTempFriends();
  Future<Map<String, dynamic>> getTempFriendDetail(String tempFriendId);
  Future<Map<String, dynamic>> deleteTempFriend(String tempFriendId);
  Future<Map<String, dynamic>> checkTempFriendStatus(String userId);
}

/// 互动联系人服务，管理互动联系人关系的查询和删除
class TempFriendService extends BaseService implements TempFriendDataSource {
  @override
  String get serviceName => 'TempFriendService';

  Map<String, dynamic> _normalizeTempFriend(Map raw) {
    final item = normalizeFriendPayload(raw);
    final tempFriendId =
        item['temp_friend_id'] ?? item['tempFriendId'] ?? item['id'];
    if (tempFriendId != null) {
      item['temp_friend_id'] = tempFriendId.toString();
      item['tempFriendId'] = tempFriendId.toString();
      item['id'] = tempFriendId.toString();
    }

    final friendId = item['friend_id'] ?? item['friend_user_id'];
    if (friendId != null) {
      item['friend_id'] = friendId;
      item['friendId'] = friendId;
      item['friend_user_id'] = friendId;
      item['friendUserId'] = friendId;
    }


    final createdAt = item['created_at'] ?? item['createdAt'];
    if (createdAt != null) {
      item['created_at'] = createdAt;
      item['createdAt'] = createdAt;
    }

    return item;
  }

  /// 获取当前用户的所有互动联系人
  @override
  Future<Map<String, dynamic>> getMyTempFriends() async {
    final response = await get('/temp-friends');
    if (!response.success) return toMap(response);

    final tempFriends = extractNormalizedList(
      response.data,
      itemNormalizer: _normalizeTempFriend,
      listKeys: const ['temp_friends', 'friends', 'items', 'list'],
    );

    return {
      ...toMap(response),
      ...buildCollectionEnvelope(
        response.data,
        primaryKey: 'temp_friends',
        items: tempFriends,
        requireExplicitTotal: true,
      ),
    };
  }

  /// 获取指定互动联系人的详细信息
  @override
  Future<Map<String, dynamic>> getTempFriendDetail(String tempFriendId) async {
    InputValidator.validateUUID(tempFriendId, '互动联系人ID');
    final response = await get('/temp-friends/$tempFriendId');
    if (!response.success) return toMap(response);

    final detail = response.data is Map
        ? _normalizeTempFriend(response.data as Map)
        : response.data;

    return {
      ...toMap(response),
      'data': detail,
      'temp_friend': detail,
    };
  }

  /// 删除指定的互动联系人关系
  @override
  Future<Map<String, dynamic>> deleteTempFriend(String tempFriendId) async {
    InputValidator.validateUUID(tempFriendId, '互动联系人ID');
    return toMap(await delete('/temp-friends/$tempFriendId'));
  }

  /// 检查互动联系人状态
  @override
  Future<Map<String, dynamic>> checkTempFriendStatus(String userId) async {
    InputValidator.validateUUID(userId, '用户ID');
    final response = await get('/temp-friends/check/$userId');
    if (!response.success) return toMap(response);

    final payload = response.data is Map
        ? _normalizeTempFriend(
            Map<String, dynamic>.from(
                (response.data as Map).cast<String, dynamic>()),
          )
        : const <String, dynamic>{};
    return {
      ...toMap(response),
      'data': payload,
      'is_temp_friend': payload['is_temp_friend'],
      'temp_friend_id': payload['temp_friend_id'],
      'tempFriendId': payload['tempFriendId'],
    };
  }
}
