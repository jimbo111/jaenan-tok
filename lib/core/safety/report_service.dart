import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

/// 신고 유형
enum ReportType {
  profanity('욕설'),
  spam('스팸'),
  threat('위협'),
  illegalContent('불법 콘텐츠'),
  other('기타');

  final String label;
  const ReportType(this.label);
}

/// 신고 항목
class ReportEntry {
  final String messageId;
  final String senderId;
  final String senderNickname;
  final String content;
  final ReportType type;
  final DateTime timestamp;
  final String? note;

  ReportEntry({
    required this.messageId,
    required this.senderId,
    required this.senderNickname,
    required this.content,
    required this.type,
    DateTime? timestamp,
    this.note,
  }) : timestamp = timestamp ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'messageId': messageId,
        'senderId': senderId,
        'senderNickname': senderNickname,
        'content': content,
        'type': type.name,
        'timestamp': timestamp.toIso8601String(),
        'note': note,
      };

  factory ReportEntry.fromJson(Map<String, dynamic> json) => ReportEntry(
        messageId: json['messageId'] as String,
        senderId: json['senderId'] as String,
        senderNickname: json['senderNickname'] as String,
        content: json['content'] as String,
        type: ReportType.values.firstWhere((e) => e.name == json['type']),
        timestamp: DateTime.parse(json['timestamp'] as String),
        note: json['note'] as String?,
      );
}

/// 콘텐츠 신고 서비스
///
/// 신고 큐를 로컬에 저장합니다.
/// 온라인 연결 시 동기화할 수 있도록 큐를 관리합니다.
class ReportService {
  static ReportService? _instance;
  static ReportService get instance => _instance ??= ReportService._();

  ReportService._();

  static const _storageKey = 'report_queue';

  /// Reports are never uploaded (no server), so cap the local queue; the
  /// whole list is rewritten to SharedPreferences on every report.
  static const maxQueuedReports = 200;

  final List<ReportEntry> _queue = [];
  List<ReportEntry> get queue => List.unmodifiable(_queue);
  int get pendingCount => _queue.length;

  /// 초기화 — 저장된 신고 큐 로드
  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = prefs.getStringList(_storageKey) ?? [];
    _queue.clear();
    for (final jsonStr in jsonList) {
      try {
        final map = jsonDecode(jsonStr) as Map<String, dynamic>;
        _queue.add(ReportEntry.fromJson(map));
      } catch (_) {
        // 손상된 항목 무시
      }
    }
  }

  /// Forgets the in-memory queue. Call after the stored queue was wiped.
  void reset() => _queue.clear();

  /// 메시지 신고
  Future<void> report({
    required String messageId,
    required String senderId,
    required String senderNickname,
    required String content,
    required ReportType type,
    String? note,
  }) async {
    final entry = ReportEntry(
      messageId: messageId,
      senderId: senderId,
      senderNickname: senderNickname,
      content: content,
      type: type,
      note: note,
    );
    _queue.add(entry);
    if (_queue.length > maxQueuedReports) {
      _queue.removeRange(0, _queue.length - maxQueuedReports);
    }
    await _save();
  }

  /// 신고 큐 초기화 (동기화 완료 후)
  Future<void> clearQueue() async {
    _queue.clear();
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonList = _queue.map((e) => jsonEncode(e.toJson())).toList();
    await prefs.setStringList(_storageKey, jsonList);
  }
}
