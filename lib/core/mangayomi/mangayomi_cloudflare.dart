import 'dart:io';

import 'package:flutter/services.dart';

import '../mihon/mihon_extension_service.dart';
import '../provider/cf_solve_needed.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

class MangayomiCloudflare {
  static const MethodChannel _channel = MethodChannel('zangetsu/mihon');

  static Future<void> solve(String url) async {
    if (!Platform.isIOS) {
      await MihonExtensionService.solveCloudflare(url);
      return;
    }

    try {
      await _channel.invokeMethod<void>('solveMangayomiCloudflare', {
        'url': url,
      });
      final host = Uri.tryParse(url)?.host;
      if (host != null && host.isNotEmpty) CfSolveNeeded.clear(host);
    } on PlatformException catch (error) {
      ErrorReporting.debug('Cloudflare solve failed: $error', context: 'mangayomi');
    } on MissingPluginException {
      ErrorReporting.debug('iOS Cloudflare solver is unavailable', context: 'mangayomi');
    }
  }
}
