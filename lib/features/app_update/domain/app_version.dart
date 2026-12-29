/// 버전 비교: 점으로 나눈 숫자를 앞에서부터 (모자란 자리는 0, 숫자가 아니면 0)
bool isVersionLower(String version, String other) {
  final List<int> left = _toNumbers(version);
  final List<int> right = _toNumbers(other);
  final int length = left.length > right.length ? left.length : right.length;
  for (int index = 0; index < length; index++) {
    final int leftNumber = index < left.length ? left[index] : 0;
    final int rightNumber = index < right.length ? right[index] : 0;
    if (leftNumber != rightNumber) return leftNumber < rightNumber;
  }
  return false;
}

List<int> _toNumbers(String version) => <int>[
  for (final String part in version.split('.')) int.tryParse(part.trim()) ?? 0,
];
