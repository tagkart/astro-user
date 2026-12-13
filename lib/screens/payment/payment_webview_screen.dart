import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../../core/app_colors.dart';

/// Result of an in-app payment.
/// [success] null = the user closed the screen before Razorpay returned.
class PaymentResult {
  final bool? success;
  final String title;
  final String message;
  const PaymentResult({this.success, this.title = '', this.message = ''});
}

/// In-app payment browser for Razorpay Payment Links (wallet recharge and
/// appointments). No external browser:
///
///  1. Opens the Razorpay hosted page inside the app.
///  2. UPI app links (upi://, intent://, phonepe://, tez://, paytmmp://…)
///     are handed to the UPI app; the user comes back here afterwards.
///  3. Razorpay redirects to /api/user/razorpay_return.php. The server
///     verifies the signature, credits the wallet / confirms the booking and
///     posts the result on the "AstroPay" channel.
///  4. The screen closes by itself and returns a [PaymentResult].
///
/// Open with [PaymentWebViewScreen.open].
class PaymentWebViewScreen extends StatefulWidget {
  final String url;
  final String title;

  const PaymentWebViewScreen({
    super.key,
    required this.url,
    this.title = 'Secure Payment',
  });

  /// Full screen above the bottom navigation bar.
  static Future<PaymentResult?> open(
    BuildContext context, {
    required String url,
    String title = 'Secure Payment',
  }) {
    return Navigator.of(context, rootNavigator: true).push<PaymentResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PaymentWebViewScreen(url: url, title: title),
      ),
    );
  }

  @override
  State<PaymentWebViewScreen> createState() => _PaymentWebViewScreenState();
}

class _PaymentWebViewScreenState extends State<PaymentWebViewScreen> {
  late final WebViewController _c;
  int _progress = 0;
  PaymentResult? _result;
  bool _closing = false;

  static const _returnPath = 'razorpay_return.php';

  @override
  void initState() {
    super.initState();
    _c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel('AstroPay', onMessageReceived: (m) => _onResult(m.message))
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
        onNavigationRequest: _onNavigation,
        onPageFinished: (url) {
          // Fallback if the page's script could not post (very old server)
          if (url.contains(_returnPath) && _result == null) {
            final paid = Uri.tryParse(url)
                    ?.queryParameters['razorpay_payment_link_status'] ==
                'paid';
            Future.delayed(const Duration(milliseconds: 800), () {
              if (_result == null) {
                _onResult(jsonEncode({
                  'ok': paid,
                  'title': paid ? 'Payment successful' : 'Payment not completed',
                  'message': '',
                }));
              }
            });
          }
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  /// http(s) stays in the app; everything else (UPI apps) goes to that app.
  NavigationDecision _onNavigation(NavigationRequest req) {
    final uri = Uri.tryParse(req.url);
    final scheme = uri?.scheme.toLowerCase() ?? '';
    if (scheme == 'http' || scheme == 'https' || scheme == 'about' ||
        scheme == 'data' || scheme == 'blob' || scheme == 'javascript') {
      return NavigationDecision.navigate;
    }
    _openExternalApp(req.url);
    return NavigationDecision.prevent;
  }

  Future<void> _openExternalApp(String url) async {
    var target = url;
    String? fallback;
    // intent://pay?...#Intent;scheme=upi;package=com.phonepe.app;S.browser_fallback_url=...;end
    if (url.startsWith('intent://')) {
      final hash = url.indexOf('#Intent;');
      final body = hash > 0 ? url.substring('intent://'.length, hash) : url.substring('intent://'.length);
      final params = hash > 0 ? url.substring(hash + 8) : '';
      String? scheme;
      for (final part in params.split(';')) {
        if (part.startsWith('scheme=')) scheme = part.substring(7);
        if (part.startsWith('S.browser_fallback_url=')) {
          fallback = Uri.decodeComponent(part.substring(23));
        }
      }
      target = '${scheme ?? 'upi'}://$body';
    }
    try {
      final ok = await launchUrl(Uri.parse(target),
          mode: LaunchMode.externalNonBrowserApplication);
      if (ok) return;
    } catch (_) {}
    try {
      final ok = await launchUrl(Uri.parse(target),
          mode: LaunchMode.externalApplication);
      if (ok) return;
    } catch (_) {}
    if (fallback != null && fallback.startsWith('http')) {
      _c.loadRequest(Uri.parse(fallback));
      return;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('This UPI app is not installed. Please choose another payment option.'),
        backgroundColor: AppColors.danger,
      ));
    }
  }

  void _onResult(String raw) {
    if (_result != null) return;
    bool ok = false;
    String title = '';
    String message = '';
    try {
      final d = jsonDecode(raw);
      if (d is Map) {
        ok = d['ok'] == true;
        title = d['title']?.toString() ?? '';
        message = d['message']?.toString() ?? '';
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() => _result =
        PaymentResult(success: ok, title: title, message: message));
    // Let the user see the result page, then go back to the app
    Future.delayed(Duration(milliseconds: ok ? 1800 : 3500), _closeWithResult);
  }

  void _closeWithResult() {
    if (!mounted || _closing) return;
    _closing = true;
    Navigator.of(context).pop(_result ?? const PaymentResult());
  }

  Future<void> _onClosePressed() async {
    if (_result != null) {
      _closeWithResult();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Cancel payment?'),
        content: const Text(
            'If you already paid, it will still be added. You can check it after going back.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Continue Payment'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: const Text('Go Back'),
          ),
        ],
      ),
    );
    if (leave == true && mounted && !_closing) {
      _closing = true;
      Navigator.of(context).pop(const PaymentResult());
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return PopScope(
      canPop: false,
      onPopInvoked: (didPop) async {
        if (didPop) return;
        // Android back: go back inside the payment page first
        if (r == null && await _c.canGoBack()) {
          _c.goBack();
          return;
        }
        _onClosePressed();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: _onClosePressed,
          ),
          title: Row(
            children: [
              const Icon(Icons.lock_rounded, size: 16, color: Colors.white70),
              const SizedBox(width: 6),
              Expanded(
                child: Text(widget.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16)),
              ),
            ],
          ),
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(3),
                  child: LinearProgressIndicator(
                    value: _progress / 100,
                    minHeight: 3,
                    color: Colors.white,
                    backgroundColor: Colors.white24,
                  ),
                )
              : null,
        ),
        body: Column(
          children: [
            Expanded(child: WebViewWidget(controller: _c)),
            if (r != null)
              SafeArea(
                top: false,
                child: Container(
                  width: double.infinity,
                  color: r.success == true
                      ? AppColors.success
                      : AppColors.danger,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        r.success == true
                            ? Icons.check_circle_rounded
                            : Icons.error_outline_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Returning to the app…',
                          style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 13,
                              color: Colors.white),
                        ),
                      ),
                      TextButton(
                        onPressed: _closeWithResult,
                        child: const Text('Back to app',
                            style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
