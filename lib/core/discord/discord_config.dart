import 'package:hutatsu/core/types/id_url_types.dart';
/// Discord Rich Presence config.
///
/// SETUP (owner, one time): create Hutatsu's own application at
/// https://discord.com/developers/applications, copy its numeric
/// **Application ID** (17-20 digits), upload a square logo under Rich
/// Presence -> Art Assets named `logo`, and register the OAuth2 redirect
/// `discord-<ID>:/authorize/callback` in the portal. Then pass the SAME
/// ID to every build surface, or the login callback scheme will not
/// match the Dart side:
///   * Dart: `--dart-define=DISCORD_APPLICATION_ID=<ID>`
///   * Android: `DISCORD_APPLICATION_ID=<ID>` env var (or
///     `-PdiscordApplicationId=<ID>`); feeds the manifest placeholder.
///   * iOS: `DISCORD_APPLICATION_ID` in ios/Flutter/Debug.xcconfig and
///     Release.xcconfig (or an xcodebuild override); feeds Info.plist.
/// Unset everywhere = '0': Rich Presence and Discord login stay disabled
/// and only the harmless discord-0 scheme is registered. The previous
/// build's application ID is not reused and must not be hardcoded.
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
      ImageUrl('https://cdn.jsdelivr.net/gh/Cukurikik/Hutatsu@main/assets/brand/hutatsu-app-icon.png');

  static const String appName = 'Hutatsu';

  /// Discord API base (v10).
  static const String api = 'https://discord.com/api/v10';

  static const ApiUrl gatewayUrl =
      ApiUrl('wss://gateway.discord.gg/?v=10&encoding=json');

  /// True once a real Application ID has been set.
  static bool get configured => configuredFor(applicationId);

  /// A real Discord Application ID is numeric, 17-20 digits; '0'
  /// (unset) and any non-numeric dart-define stay unconfigured.
  static final RegExp _applicationIdPattern = RegExp(r'^[0-9]{17,20}$');

  static bool configuredFor(AppId id) =>
      _applicationIdPattern.hasMatch(id);
}
