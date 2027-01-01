import 'package:web/web.dart' as web;

void clearBillingQueryParams() {
  try {
    final uri = Uri.base;
    if (!uri.queryParameters.containsKey('billing') &&
        !uri.queryParameters.containsKey('session_id')) {
      return;
    }
    final remaining = Map<String, String>.from(uri.queryParameters)
      ..remove('billing')
      ..remove('session_id');
    final cleaned = uri.replace(
      queryParameters: remaining.isEmpty ? null : remaining,
    );
    web.window.history.replaceState(null, '', cleaned.toString());
  } catch (_) {}
}
