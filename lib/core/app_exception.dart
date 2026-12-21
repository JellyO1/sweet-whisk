/// A business-rule failure whose message is looked up in the localization
/// catalogue using `error.<code>`.
class AppException implements Exception {
  const AppException(this.code, {this.params = const {}});

  final String code;
  final Map<String, Object?> params;

  @override
  String toString() => 'AppException($code)';
}
