import 'package:flutter/services.dart';

import '../mihon/mihon_extension_service.dart';
import '../platform/platform_info.dart';
import '../provider/cf_solve_needed.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class MangayomiCloudflare {
  static const MethodChannel _channel = MethodChannel('zangetsu/mihon');

  static Future<void> solve(
    WebUrl url, {
    PlatformInfo? platform,
  }) async {
    if (!((platform ?? PlatformInfo.system()).isIos)) {
      await MihonExtensionService.solveCloudflare(url);
      return;
    }

    try {
      await _channel.invokeMethod<void>('solveMangayomiCloudflare', {
        'url': url,
      });
      final host = Uri.tryParse(url)?.host;
      if (host != null && host.isNotEmpty) CfSolveNeeded.clear(HostName(host));
    } on PlatformException catch (error) {
      ErrorReporting.debug('Cloudflare solve failed: $error', context: 'mangayomi');
    } on MissingPluginException {
      ErrorReporting.debug('iOS Cloudflare solver is unavailable', context: 'mangayomi');
    }
  }
}
