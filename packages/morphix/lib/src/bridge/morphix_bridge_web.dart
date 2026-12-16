import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:web/web.dart' as web;

typedef MorphixMessageCallback = void Function(Map<String, dynamic> message);

/// Web `postMessage` and URL query bridge built on `package:web` + `dart:js_interop`.
class MorphixBridge {
  JSFunction? _listener;

  void listen(MorphixMessageCallback onMessage) {
    dispose();
    _listener = ((web.Event event) {
      final messageEvent = event as web.MessageEvent;
      final rawData = messageEvent.data;
      if (rawData == null) {
        return;
      }

      Map<String, dynamic>? parsed;
      if (rawData.isA<JSString>()) {
        final text = (rawData as JSString).toDart;
        try {
          final decoded = jsonDecode(text);
          if (decoded is Map<String, dynamic>) {
            parsed = decoded;
          } else if (decoded is Map) {
            parsed = Map<String, dynamic>.from(decoded);
          }
        } catch (_) {
          return;
        }
      }

      if (parsed == null || parsed['source'] != 'morphix-studio') {
        return;
      }
      onMessage(parsed);
    }).toJS;

    web.window.addEventListener('message', _listener);
  }

  void postReady(Map<String, dynamic> payload) {
    final parent = web.window.parent;
    if (parent == null) {
      return;
    }
    final envelope = <String, dynamic>{'source': 'morphix-flutter', ...payload};
    parent.postMessage(jsonEncode(envelope).toJS, '*'.toJS);
  }

  void replaceUrlQuery(Map<String, String> params) {
    final current = Uri.base;
    final nextQuery = Map<String, String>.from(current.queryParameters);
    for (final entry in params.entries) {
      if (entry.value.isEmpty) {
        nextQuery.remove(entry.key);
      } else {
        nextQuery[entry.key] = entry.value;
      }
    }
    final nextUri = current.replace(
      queryParameters: nextQuery.isEmpty ? null : nextQuery,
    );
    web.window.history.replaceState(null, '', nextUri.toString());
  }

  void dispose() {
    if (_listener != null) {
      web.window.removeEventListener('message', _listener);
      _listener = null;
    }
  }
}

Uri galleryViewUri(int viewId) =>
    Uri.parse((ui_web.views.getInitialData(viewId) as JSString).toDart);
