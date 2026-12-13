/// 한국어 키워드 필터
///
/// 욕설/유해 콘텐츠를 필터링합니다.
/// 자모 분리, 특수문자 삽입 등 우회 시도에 대응합니다.
class KeywordFilter {
  static KeywordFilter? _instance;
  static KeywordFilter get instance => _instance ??= KeywordFilter._();

  KeywordFilter._();

  /// 기본 한국어 욕설/유해 단어 목록 (substring match)
  /// 실제 배포 시 더 포괄적인 목록으로 교체해야 합니다.
  static const List<String> _defaultBadWords = [
    '시발', '씨발', '씨빨', '시빨', '씨바',
    '지랄', '병신', '미친놈', '미친년', '개새끼',
    '느금마', '니미', '니엄마',
    '좆', '쌍놈', '쌍년',
    '엿먹어',
    '개같', '개년', '개놈',
    '썅', '빡대가리',
  ];

  /// Words that are insults on their own but also occur inside ordinary
  /// emergency sentences: "사람이 죽어가요", "전기가 꺼져서", "태풍이 닥쳐온다",
  /// "아무것도 보지 못했어요", "자지 마세요", "새끼손가락", "3시 바로".
  /// They are filtered only when they are the entire message, so a rescue
  /// message is never altered.
  static const List<String> _defaultStandaloneWords = [
    '시바', '꺼져', '닥쳐', '죽어', '죽여',
    '꺼지', '닥치', '보지', '자지', '새끼',
  ];

  /// Evasion characters tolerated between the letters of a word ("시.발",
  /// "시*발"). Whitespace is deliberately not included: allowing it made
  /// syllables of neighboring words match ("혼자 지하에" → "자지").
  static const _separatorClass = r'[.,!?*#@\-_~+=/\\]*';

  /// Strips all separators and whitespace (standalone-word comparison).
  static final _stripPattern = RegExp(r'[\s.,!?*#@\-_~+=/\\]');

  /// 자모 조합 우회 대응 맵 (초성 → 완성형)
  static const Map<String, String> _choseongMap = {
    'ㅅㅂ': '시발', 'ㅆㅂ': '씨발', 'ㅂㅅ': '병신',
    'ㅈㄹ': '지랄', 'ㄲㅈ': '꺼져', 'ㄷㅊ': '닥쳐',
    'ㅅㄲ': '새끼', 'ㄱㅅㄲ': '개새끼', 'ㅁㅊ': '미친',
  };

  final List<String> _badWords = List.from(_defaultBadWords);
  final Set<String> _standaloneWords = Set.from(_defaultStandaloneWords);

  /// Detection and masking pattern; rebuilt when the word list changes.
  RegExp? _pattern;
  RegExp get _compiled => _pattern ??= _buildPattern();

  RegExp _buildPattern() {
    final words = [..._badWords, ..._choseongMap.keys]
        .where((w) => w.isNotEmpty)
        .toList()
      ..sort((a, b) => b.length.compareTo(a.length)); // longest match first
    if (words.isEmpty) return RegExp(r'(?!)'); // matches nothing
    final alternatives = words.map((w) => w.runes
        .map((r) => RegExp.escape(String.fromCharCode(r)))
        .join(_separatorClass));
    return RegExp(alternatives.join('|'), caseSensitive: false);
  }

  /// 필터 단어 추가
  void addWord(String word) {
    if (!_badWords.contains(word)) {
      _badWords.add(word);
      _pattern = null;
    }
  }

  /// 필터 단어 제거
  void removeWord(String word) {
    _badWords.remove(word);
    _standaloneWords.remove(word);
    _pattern = null;
  }

  /// 텍스트에 유해 단어가 포함되어 있는지 확인
  bool containsBadWord(String text) =>
      _isStandaloneInsult(text) || _compiled.hasMatch(text);

  /// 유해 단어를 마스킹 처리
  ///
  /// Masks exactly what [containsBadWord] detects, so a flagged message is
  /// never passed through unmasked.
  String maskBadWords(String text) {
    if (_isStandaloneInsult(text)) return '***';
    return text.replaceAll(_compiled, '***');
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

  bool _isStandaloneInsult(String text) =>
      _standaloneWords.contains(text.toLowerCase().replaceAll(_stripPattern, ''));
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
