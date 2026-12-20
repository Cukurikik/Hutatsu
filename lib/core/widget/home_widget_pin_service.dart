import 'package:home_widget/home_widget.dart';

import '../platform/platform_info.dart';

/// Which existing Continue widget the user asks the launcher to
/// pin. Closed allowlist: callers can never name an arbitrary
/// provider class, so no other app's (or a future internal)
/// widget can be pinned through this seam.
enum HomeWidgetPinTarget {
  wide('com.hutatsu.app.ContinueWidgetWide'),
  small('com.hutatsu.app.ContinueWidgetSmall'),
  nextEpisode('com.hutatsu.app.NextEpisodeWidgetWide');

  const HomeWidgetPinTarget(this.qualifiedAndroidName);

  /// Fully qualified Android AppWidgetProvider class name
  /// (manifest receivers `.ContinueWidgetWide`/`.ContinueWidgetSmall`
  /// in package `com.hutatsu.app`).
  final String qualifiedAndroidName;

  /// Whether [androidClassName] from
  /// `HomeWidget.getInstalledWidgets` names this provider.
  ///
  /// home_widget 0.11.0's Android side reports
  /// `ComponentName.shortClassName`, which for a provider in the
  /// application package is the leading-dot form
  /// (`.ContinueWidgetWide`), NOT the fully qualified name above.
  /// Comparing only against [qualifiedAndroidName] therefore
  /// counted zero installed widgets on every real Android device.
  /// The fully qualified form is still accepted because a build
  /// whose applicationId differs from the class package (the
  /// `.nightly`/`.vpstest` suffixes) makes `shortClassName`
  /// return the full class name. Exact match only: lookalike
  /// class names from another package never count.
  bool matchesAndroidClassName(String? androidClassName) {
    if (androidClassName == null) return false;
    if (androidClassName == qualifiedAndroidName) return true;
    final simpleName = qualifiedAndroidName.split('.').last;
    return androidClassName == '.$simpleName';
  }
}

/// Honest outcome of a pin request. [requested] only means the
/// launcher was asked; Android gives no confirmation that the
/// user accepted, so nothing here claims the widget was added.
enum HomeWidgetPinResult {
  requested,
  gated,
  unsupportedPlatform,
  unsupportedLauncher,
  failed,
}

/// Asks whether the launcher supports pin requests
/// (`HomeWidget.isRequestPinWidgetSupported` in production).
typedef HomeWidgetPinSupported = Future<bool?> Function();

/// Requests a pin for one qualified provider name
/// (`HomeWidget.requestPinWidget` in production).
typedef HomeWidgetPinRequest =
    Future<void> Function(String qualifiedAndroidName);

/// Lists installed widgets (`HomeWidget.getInstalledWidgets` in
/// production). Only class names/kinds are read; labels and
/// configuration are never touched, logged, or returned.
typedef HomeWidgetInstalled = Future<List<HomeWidgetInfo>> Function();

/// home_widget 0.11.0 seam (pub.dev round): pin request +
/// installed count for the Continue widget that already exists.
///
/// Scope is deliberately narrow: pin/status only. Snapshot
/// data flows through ContinueWidgetService's gated senders
/// (legacy Android channel + the sanitized home_widget mirror
/// in home_widget_transport.dart, iOS App Group via the
/// companion channel), whose serialized queue owns clear and
/// downgrade. This seam never saves widget data, never sets
/// an App Group id, and never carries a title, cover, query,
/// source/show id, or token — only the two allowlisted
/// provider class names above.
///
/// iOS has no pin API and WidgetKit provisioning (App Group
/// capability in the owner's profile) is an owner gate, so iOS
/// honestly reports [HomeWidgetPinResult.unsupportedPlatform]
/// for pinning; the existing WidgetKit extension keeps working
/// through its current transport. No App Group or provisioning
/// is invented here.
///
/// Gate is fail-closed, mirroring the snapshot gate: pinning
/// and counting happen only for a loaded identity, a non-Kids
/// profile, and incognito off, on an Android phone (never TV).
/// A gated call touches no plugin method at all.
class HomeWidgetPinService {
  HomeWidgetPinService({
    required bool Function() identityLoaded,
    required bool Function() isKids,
    required bool Function() incognito,
    PlatformInfo? platform,
    bool Function()? isTv,
    HomeWidgetPinSupported? pinSupported,
    HomeWidgetPinRequest? pinRequest,
    HomeWidgetInstalled? installed,
  }) : _identityLoaded = identityLoaded,
       _isKids = isKids,
       _incognito = incognito,
       _platform = platform ?? PlatformInfo.system(),
       _isTv = isTv ?? (() => false),
       _pinSupported =
           pinSupported ?? HomeWidget.isRequestPinWidgetSupported,
       _pinRequest =
           pinRequest ??
           ((name) =>
               HomeWidget.requestPinWidget(qualifiedAndroidName: name)),
       _installed = installed ?? HomeWidget.getInstalledWidgets;

  final bool Function() _identityLoaded;
  final bool Function() _isKids;
  final bool Function() _incognito;
  final PlatformInfo _platform;
  final bool Function() _isTv;
  final HomeWidgetPinSupported _pinSupported;
  final HomeWidgetPinRequest _pinRequest;
  final HomeWidgetInstalled _installed;

  /// iOS WidgetKit kind of the existing Continue widget
  /// (`ContinueWidget.kind` in the RemoteActivity appex).
  static const String iosContinueKind = 'HutatsuContinueWidget';

  bool get _gateOpen =>
      _identityLoaded() && !_isKids() && !_incognito();

  /// Whether the pin tile may be offered at all: Android phone
  /// only. The live gate is re-checked on tap in [requestPin],
  /// so a profile flip between render and tap cannot pin.
  bool get pinOffered => _platform.isAndroid && !_isTv();

  /// Asks the launcher to pin [target]. Never throws.
  Future<HomeWidgetPinResult> requestPin([
    HomeWidgetPinTarget target = HomeWidgetPinTarget.wide,
  ]) async {
    if (!_platform.isAndroid || _isTv()) {
      return HomeWidgetPinResult.unsupportedPlatform;
    }
    if (!_gateOpen) return HomeWidgetPinResult.gated;
    try {
      final supported = await _pinSupported();
      // Re-gate after the await: a Kids/incognito flip while
      // the launcher check was in flight must not pin.
      if (!_gateOpen) return HomeWidgetPinResult.gated;
      if (supported != true) {
        return HomeWidgetPinResult.unsupportedLauncher;
      }
      await _pinRequest(target.qualifiedAndroidName);
      return HomeWidgetPinResult.requested;
    } catch (_) {
      // Plugin/launcher failure is reported, never surfaced as
      // a crash and never logged with any payload.
      return HomeWidgetPinResult.failed;
    }
  }

  /// How many Continue widgets are currently pinned, or null
  /// when unknown (gated, unsupported platform, or plugin
  /// failure) — unknown is never reported as zero. Android
  /// counts instances of the two allowlisted providers; iOS
  /// counts the Continue kind (WidgetKit reports kinds, not
  /// instances). Other widgets are ignored.
  Future<int?> installedContinueCount() async {
    if (!_gateOpen) return null;
    if (!_platform.isAndroid && !_platform.isIos) return null;
    if (_isTv()) return null;
    try {
      final widgets = await _installed();
      if (!_gateOpen) return null;
      var count = 0;
      for (final widget in widgets) {
        final androidName = widget.androidClassName;
        // Continue only: the next-episode widget is a different
        // surface and must not inflate this count.
        if (HomeWidgetPinTarget.wide.matchesAndroidClassName(androidName) ||
            HomeWidgetPinTarget.small.matchesAndroidClassName(androidName)) {
          count++;
        } else if (widget.iOSKind == iosContinueKind) {
          count++;
        }
      }
      return count;
    } catch (_) {
      return null;
    }
  }
}
