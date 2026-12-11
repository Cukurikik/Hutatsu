import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_toast.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Future<void> copyPlaybackLink(BuildContext context, WebUrl url) async {
  if (url.isEmpty) return;
  try {
    await Clipboard.setData(ClipboardData(text: url));
    if (context.mounted) showAppToast(context, 'Link copied');
  } on PlatformException {
    if (context.mounted) showAppToast(context, 'Could not copy link');
  }
}
