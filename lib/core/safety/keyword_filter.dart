/// 한국어 키워드 필터
///
/// 욕설/유해 콘텐츠를 필터링합니다.
/// 자모 분리, 특수문자 삽입 등 우회 시도에 대응합니다.
class KeywordFilter {
  static KeywordFilter? _instance;
  static KeywordFilter get instance => _instance ??= KeywordFilter._();

  KeywordFilter._();

  /// 기본 한국어 욕설/유해 단어 목록
  /// 실제 배포 시 더 포괄적인 목록으로 교체해야 합니다.
  static const List<String> _defaultBadWords = [
    '시발', '씨발', '씨빨', '시빨', '씨바', '시바',
    '지랄', '병신', '미친놈', '미친년', '개새끼',
    '꺼져', '닥쳐', '죽어', '죽여',
    '느금마', '니미', '니엄마',
    '좆', '보지', '자지',
    '새끼', '쌍놈', '쌍년',
    '엿먹어', '꺼지', '닥치',
    '개같', '개년', '개놈',
    '썅', '빡대가리',
  ];

  /// 특수문자/공백 제거용 패턴
  static final _stripPattern = RegExp(r'[\s\.\,\!\?\*\#\@\-\_\~\+\=\/\\]');

  /// 자모 조합 우회 대응 맵 (초성 → 완성형)
  static const Map<String, String> _choseongMap = {
    'ㅅㅂ': '시발', 'ㅆㅂ': '씨발', 'ㅂㅅ': '병신',
    'ㅈㄹ': '지랄', 'ㄲㅈ': '꺼져', 'ㄷㅊ': '닥쳐',
    'ㅅㄲ': '새끼', 'ㄱㅅㄲ': '개새끼', 'ㅁㅊ': '미친',
  };

  final List<String> _badWords = List.from(_defaultBadWords);

  /// 필터 단어 추가
  void addWord(String word) {
    if (!_badWords.contains(word)) {
      _badWords.add(word);
    }
  }

  /// 필터 단어 제거
  void removeWord(String word) {
    _badWords.remove(word);
  }

  /// 텍스트에 유해 단어가 포함되어 있는지 확인
  bool containsBadWord(String text) {
    final normalized = _normalize(text);

    for (final word in _badWords) {
      if (normalized.contains(word)) return true;
    }

    // 초성 우회 검사
    for (final entry in _choseongMap.entries) {
      if (normalized.contains(entry.key)) return true;
    }

    return false;
  }

  /// 유해 단어를 마스킹 처리
  String maskBadWords(String text) {
    var result = text;

    for (final word in _badWords) {
      final pattern = RegExp(RegExp.escape(word), caseSensitive: false);
      result = result.replaceAll(pattern, '***');
    }

    return result;
  }

  /// 필터 결과 반환
  FilterResult check(String text) {
    if (containsBadWord(text)) {
      return FilterResult(
        isClean: false,
        maskedText: maskBadWords(text),
        originalText: text,
      );
    }
    return FilterResult(
      isClean: true,
      maskedText: text,
      originalText: text,
    );
  }

  /// 텍스트 정규화 (우회 방지)
  String _normalize(String text) {
    var normalized = text.toLowerCase();
    // 특수문자/공백 제거
    normalized = normalized.replaceAll(_stripPattern, '');
    return normalized;
  }
}

/// 필터 결과
class FilterResult {
  final bool isClean;
  final String maskedText;
  final String originalText;

  const FilterResult({
    required this.isClean,
    required this.maskedText,
    required this.originalText,
  });
}
