// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;

class UrlSyncBridge {
  static String currentUrl() {
    try {
      return html.window.location.href;
    } catch (_) {
      return '';
    }
  }

  static void replaceUrl(String url) {
    try {
      if (url.isEmpty) return;
      html.window.history.replaceState(null, '', url);
    } catch (_) {
      // Ignore history API errors in restricted environments.
    }
  }
}
