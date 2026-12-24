import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:heart_lake/data/datasources/cache_service.dart';
import 'package:heart_lake/data/datasources/stone_service.dart';
import 'package:heart_lake/data/datasources/websocket_manager.dart';
import 'package:heart_lake/domain/entities/stone.dart';
import 'package:heart_lake/presentation/providers/stone_provider.dart';

class _Feed extends Fake implements StoneDataSource {
  final calls = <Completer<Map<String, dynamic>>>[];

  @override
  Future<Map<String, dynamic>> getStones({
    int page = 1,
    int pageSize = 20,
    String sort = 'latest',
  }) {
    final request = Completer<Map<String, dynamic>>();
    calls.add(request);
    return request.future;
  }

  void resolve(int index, {bool more = false}) {
    calls[index]
        .complete({'success': true, 'stones': <Stone>[], 'has_more': more});
  }
}

class _Rooms extends Fake implements RoomSubscriptionClient {
  @override
  void on(String eventType, void Function(Map<String, dynamic>) listener) {}
  @override
  void off(String eventType, [void Function(Map<String, dynamic>)? listener]) {}
}

void main() {
  late _Feed feed;
  late StoneProvider provider;
  setUp(() {
    feed = _Feed();
    provider = StoneProvider(
        stoneService: feed, cache: CacheService(), wsManager: _Rooms());
  });
  tearDown(() {
    provider.dispose();
    CacheService().clear();
  });

  test('加载过程中多次刷新合并为一次补拉', () async {
    final active = provider.loadStones(refresh: true);
    await provider.loadStones(refresh: true);
    await provider.loadStones(refresh: true);
    feed.resolve(0);
    await Future<void>.delayed(Duration.zero);
    expect(feed.calls, hasLength(2));
    feed.resolve(1, more: true);
    await active;
    expect(provider.hasMore, isTrue);
    expect(provider.isLoading, isFalse);
  });

  test('上一轮分页响应不能覆盖刷新后的状态', () async {
    final initial = provider.loadStones(refresh: true);
    feed.resolve(0, more: true);
    await initial;
    final next = provider.loadMore();
    final refresh = provider.loadStones(refresh: true);
    feed.resolve(2);
    await refresh;
    feed.resolve(1, more: true);
    await next;
    expect(provider.hasMore, isFalse);
    expect(provider.isLoadingMore, isFalse);
    expect(provider.currentPage, 1);
  });

  test('退出登录后丢弃未完成的请求', () async {
    final active = provider.loadStones(refresh: true);
    provider.clear();
    feed.resolve(0);
    await active;
    expect(provider.hasMore, isTrue);
    expect(provider.isLoading, isFalse);
  });
}
