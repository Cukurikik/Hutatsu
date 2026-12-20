import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'auth_guard.dart';

/// Cloudflare Turnstile challenge for password auth (S2).
///
/// Rendered only when [TurnstileConfig.isConfigured]; the auth
/// screens check that first, so an unconfigured build never
/// creates a WebView. The widget page is a fixed local document
/// served under the allowlisted hostname, loading only
/// Cloudflare's Turnstile script; navigation anywhere else is
/// blocked. The site key reaches the page JSON-encoded and was
/// already shape-validated by [TurnstileConfig], so it cannot
/// break out of the script.
///
/// Tokens are single-use and live 300 seconds: [onTokenChanged]
/// reports the fresh token, then null again on expiry, error, or
/// [TurnstileWidgetState.reset], which the caller must invoke
/// after every attempt whatever its outcome. No token is stored.
class TurnstileWidget extends StatefulWidget {
  const TurnstileWidget({
    super.key,
    required this.config,
    required this.onTokenChanged,
  });

  final TurnstileConfig config;
  final ValueChanged<String?> onTokenChanged;

  @override
  State<TurnstileWidget> createState() => TurnstileWidgetState();
}

class TurnstileWidgetState extends State<TurnstileWidget> {
  late final WebViewController _controller;
  String? _token;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.transparent)
      ..addJavaScriptChannel(
        'HutatsuTurnstile',
        onMessageReceived: _onMessage,
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            final allowed =
                uri == null ||
                uri.scheme == 'about' ||
                uri.scheme == 'data' ||
                uri.host == 'challenges.cloudflare.com';
            return allowed
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ),
      )
      ..loadHtmlString(
        _pageHtml(widget.config.siteKey),
        baseUrl: 'https://${widget.config.hostname}/',
      );
  }

  void _onMessage(JavaScriptMessage message) {
    final token = message.message;
    // Empty message = expired/error callback: the previous token
    // is dead and must not be sent.
    final next = isWellFormedCaptchaToken(token) ? token : null;
    if (next == _token) return;
    _token = next;
    widget.onTokenChanged(next);
  }

  /// Clears the spent token and asks Turnstile for a fresh
  /// challenge. Call after every auth attempt: a token the server
  /// already redeemed would be rejected as a duplicate.
  Future<void> reset() async {
    if (_token != null) {
      _token = null;
      widget.onTokenChanged(null);
    }
    try {
      await _controller.runJavaScript(
        'if (window.hutatsuWidgetId !== undefined) '
        '{ turnstile.reset(window.hutatsuWidgetId); }',
      );
    } catch (_) {
      // Page not ready yet; the next callback still delivers a
      // fresh token, and the gate refuses attempts without one.
    }
  }

  @override
  void dispose() {
    // WebViewController has no dispose of its own; the platform view
    // dies with the widget. Detach the JS channel so no page callback
    // can reach this State after unmount, and stop the challenge page
    // so its timers/network do not outlive the auth form. Both calls
    // are best-effort: a platform without the channel must not turn
    // unmount into an unhandled async error.
    unawaited(
      _controller
          .removeJavaScriptChannel('HutatsuTurnstile')
          .catchError((Object _) {}),
    );
    unawaited(
      _controller
          .loadRequest(Uri.parse('about:blank'))
          .catchError((Object _) {}),
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Managed Turnstile renders at most ~300x65 in compact form;
    // reserve that space so the form does not jump.
    return SizedBox(
      height: 72,
      child: WebViewWidget(controller: _controller),
    );
  }

  static String _pageHtml(String siteKey) => '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>body{margin:0;background:transparent;display:flex;justify-content:center}</style>
<script>
function hutatsuRender() {
  window.hutatsuWidgetId = turnstile.render('#challenge', {
    sitekey: ${jsonEncode(siteKey)},
    callback: function(token) { HutatsuTurnstile.postMessage(token); },
    'expired-callback': function() { HutatsuTurnstile.postMessage(''); },
    'error-callback': function() { HutatsuTurnstile.postMessage(''); }
  });
}
</script>
<script src="https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit&onload=hutatsuRender" async defer></script>
</head>
<body>
<div id="challenge"></div>
</body>
</html>
''';
}
