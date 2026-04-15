import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/safety/block_service.dart';

/// 차단 서비스 초기화
final blockServiceInitProvider = FutureProvider<void>((ref) async {
  await BlockService.instance.initialize();
});

/// 차단된 피어 목록
final blockedPeersProvider = Provider<Set<String>>((ref) {
  ref.watch(blockServiceInitProvider);
  return BlockService.instance.blockedPeers;
});
