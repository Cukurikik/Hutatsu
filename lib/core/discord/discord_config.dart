import 'package:hutatsu/core/types/id_url_types.dart';
/// Discord Rich Presence config.
///
/// SETUP (one time): https://discord.com/developers/applications → New
/// Application → copy its **Application ID** into [applicationId] below. Upload
/// a square logo under Rich Presence → Art Assets named `logo` (that's the
/// small icon). Until [applicationId] is a real id, RPC stays disabled.
class DiscordConfig {
  DiscordConfig._();

  /// Hutatsu's own Discord Application ID, supplied at build time via
  /// --dart-define=DISCORD_APPLICATION_ID=... . Unset ('0') = Rich
  /// Presence disabled: the previous build's application belonged to
  /// the legacy project, so it is not reused.
  static const AppId applicationId = AppId(
    String.fromEnvironment('DISCORD_APPLICATION_ID', defaultValue: '0'),
  );

  /// Rich-Presence art-asset key for a named portal upload (optional). We
  /// prefer [appLogoUrl] via the external-assets API so browsing doesn't
  /// fall back to Discord's question-mark placeholder when `logo` isn't
  /// uploaded in the Developer Portal.
  static const String appLogoAsset = 'logo';

  /// Public square app icon Discord can proxy (same file as the launcher).
  static const ImageUrl appLogoUrl =
      ImageUrl('https://cdn.jsdelivr.net/gh/Cukurikik/Hutatsu@main/assets/icon/app_icon.png');

  static const String appName = 'Hutatsu';

  /// Discord API base (v10).
  static const String api = 'https://discord.com/api/v10';

  static const ApiUrl gatewayUrl =
      ApiUrl('wss://gateway.discord.gg/?v=10&encoding=json');

  /// True once a real Application ID has been set.
  static bool get configured => configuredFor(applicationId);

  static bool configuredFor(AppId id) => id.length >= 17 && id != '0';
}
