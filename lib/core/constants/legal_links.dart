import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../widgets/api_feedback.dart';

/// The published legal pages. Linked from sign-up (Terms consent) and Settings.
class LegalLinks {
  LegalLinks._();

  static const privacyPolicy = 'https://dandcollection.com/privacy-policy/';
  static const terms = 'https://dandcollection.com/terms-and-conditions/';

  /// Opens [url] in an in-app browser. If nothing can open it, copies the link instead.
  static Future<void> open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    var opened = false;
    try {
      opened = await launchUrl(Uri.parse(url), mode: LaunchMode.inAppBrowserView);
    } on PlatformException {
      opened = false;
    }
    if (opened || !context.mounted) return;
    await Clipboard.setData(ClipboardData(text: url));
    if (messenger != null && context.mounted) showAppMessage(context, 'Couldn’t open the page. Link copied: $url');
  }
}
