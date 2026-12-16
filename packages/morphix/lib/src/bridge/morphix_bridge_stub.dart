typedef MorphixMessageCallback = void Function(Map<String, dynamic> message);

/// No-op bridge implementation for non-web targets (widget tests, mobile/desktop).
class MorphixBridge {
  void listen(MorphixMessageCallback onMessage) {}

  void postReady(Map<String, dynamic> payload) {}

  void replaceUrlQuery(Map<String, String> params) {}

  void dispose() {}
}

Uri galleryViewUri(int viewId) => Uri.base;
