import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_toast.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Future<void> copyPlaybackLink(BuildContext context, WebUrl url) async {
  // Source URLs are untrusted: a whitespace-only value is no link at
  // all, and padding around a real link would copy a broken URL.
  final link = url.trim();
  if (link.isEmpty) return;
  try {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) showAppToast(context, 'Link copied');
  } on PlatformException {
    if (context.mounted) showAppToast(context, 'Could not copy link');
  }
}
