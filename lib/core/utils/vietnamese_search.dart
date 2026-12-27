/// Vietnamese diacritic-insensitive search normalizer (handles both NFC
/// precomposed Vietnamese characters and NFD combining marks, plus `đ`/`Đ`).
class VietnameseSearch {
  const VietnameseSearch._();

  static const Map<String, String> _charMap = {
    'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
    'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
    'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
    'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
    'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
    'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i',
    'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
    'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
    'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
    'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
    'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
    'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
    'đ': 'd',
  };

  static final RegExp _combiningMarks = RegExp(r'[\u0300-\u036f]');
  static final RegExp _multiSpace = RegExp(r'\s+');

  /// Normalizes [input] to lowercase ASCII without Vietnamese diacritics.
  static String normalize(String input) {
    if (input.isEmpty) return '';
    final lower = input.toLowerCase().replaceAll(_combiningMarks, '');
    final sb = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      sb.write(_charMap[ch] ?? ch);
    }
    return sb.toString().trim().replaceAll(_multiSpace, ' ');
  }

  /// Returns true when every whitespace-separated token in [query] matches
  /// [fields] regardless of Vietnamese accents or casing.
  static bool matchesQuery(Iterable<String?> fields, String query) {
    final normQuery = normalize(query);
    if (normQuery.isEmpty) return true;
    final tokens = normQuery.split(' ').where((t) => t.isNotEmpty).toList();
    if (tokens.isEmpty) return true;

    final haystack = normalize(
      fields.whereType<String>().where((s) => s.isNotEmpty).join(' '),
    );
    if (haystack.isEmpty) return false;
    for (final token in tokens) {
      if (!haystack.contains(token)) return false;
    }
    return true;
  }
}
