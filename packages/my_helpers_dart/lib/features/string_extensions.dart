extension StringXHelpers on String {
  /// Returns substring safely.
  /// If `start` or `end` are out of bounds, they are clamped.
  /// If `start >= end`, returns an empty string.
  /// Appends `...` when a non-empty slice omits the end of the string.
  String safeSubstring(int start, int end) {
    if (isEmpty) return '';

    final s = start.clamp(0, length);
    final e = end.clamp(0, length);

    if (s >= e) return '';
    final slice = substring(s, e);
    return e < length ? '$slice...' : slice;
  }

  /// Convenience version: substring with max length limit.
  /// Example: text.safeMax(40)
  String safeMax(int maxLength) {
    if (maxLength <= 0) return '';
    if (length <= maxLength) return this;
    return substring(0, maxLength);
  }
}
