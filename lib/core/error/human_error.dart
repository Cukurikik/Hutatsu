import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../l10n/app_localizations.dart';
import 'exceptions.dart';
import 'failure.dart';
import 'network_failure.dart';

/// P7: one human-error mapping for every surface that used to interpolate a
/// raw `'$e'` into a snackbar. The raw text can carry URLs, tokens, file
/// paths and stack fragments, and it is never in the user's language, so it
/// belongs in the log (ErrorReporting) only. What the user sees is a fixed
/// localized sentence that says what happened AND what to do next; the
/// classifier below is the only place that reads the raw error, and it
/// returns a kind, never text.
enum HumanErrorKind {
  offline,
  timeout,
  rateLimited,
  blocked,
  notFound,
  server,
  invalid,
  storage,
  unknown,
}

/// Classifies [error] fail-closed: typed errors first, then narrow string
/// signatures. Anything unrecognized is [HumanErrorKind.unknown] — a generic
/// human sentence, never the raw message.
HumanErrorKind classifyHumanError(Object? error) {
  if (error == null) return HumanErrorKind.unknown;
  if (error is Failure) {
    return switch (error) {
      OfflineFailure() => HumanErrorKind.offline,
      TimeoutFailure() => HumanErrorKind.timeout,
      RateLimitedFailure() => HumanErrorKind.rateLimited,
      CloudflareFailure() => HumanErrorKind.blocked,
      UnknownFailure() => classifyHumanError(error.cause),
    };
  }
  if (error is CloudflareRequiredException) return HumanErrorKind.blocked;
  if (error is TimeoutException) return HumanErrorKind.timeout;
  if (error is FileSystemException) return HumanErrorKind.storage;
  if (error is FormatException) return HumanErrorKind.invalid;
  if (error is NetworkException) {
    final byStatus = _kindForStatus(error.statusCode);
    if (byStatus != null) return byStatus;
  }
  if (error is DioException) {
    final byStatus = _kindForStatus(error.response?.statusCode);
    if (byStatus != null) return byStatus;
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      // A Dio timeout is "nothing came back in time"; isOfflineError also
      // claims it, but timeout is the more actionable sentence here.
      return HumanErrorKind.timeout;
    }
    if (error.type == DioExceptionType.badCertificate) {
      return HumanErrorKind.blocked;
    }
  }
  if (isOfflineError(error)) return HumanErrorKind.offline;

  final s = error.toString().toLowerCase();
  // Anchored status only: a bare number in a URL or token must not
  // reclassify the error (e.g. ".../503/token" is not a server error).
  final status = RegExp(
    r'(?:http|status(?: code)?|statuscode)[^0-9]{0,3}([1-5][0-9][0-9])\b',
  ).firstMatch(s);
  if (status != null) {
    final byStatus = _kindForStatus(int.parse(status.group(1)!));
    if (byStatus != null) return byStatus;
  }
  if (s.contains('cloudflare') ||
      s.contains('captcha') ||
      s.contains('just a moment')) {
    return HumanErrorKind.blocked;
  }
  if (s.contains('timed out') || s.contains('timeout')) {
    return HumanErrorKind.timeout;
  }
  if (s.contains('too many requests') || s.contains('rate limit')) {
    return HumanErrorKind.rateLimited;
  }
  if (s.contains('network error') || s.contains('connection refused')) {
    return HumanErrorKind.offline;
  }
  if (s.contains('not found')) return HumanErrorKind.notFound;
  if (s.contains('permission denied') ||
      s.contains('no space left') ||
      s.contains('read-only file system')) {
    return HumanErrorKind.storage;
  }
  if (s.contains('malformed') ||
      s.contains('unreadable') ||
      s.contains('invalid') ||
      // ProviderRepoException phrasing: "Repo URL is not valid",
      // "Manifest is not valid JSON: ..." — the link/data is wrong,
      // which is exactly the invalid sentence's recovery action.
      s.contains('not valid') ||
      s.contains('could not parse') ||
      s.contains('failed to parse')) {
    return HumanErrorKind.invalid;
  }
  return HumanErrorKind.unknown;
}

HumanErrorKind? _kindForStatus(int? status) => switch (status) {
      401 || 403 => HumanErrorKind.blocked,
      404 || 410 => HumanErrorKind.notFound,
      408 => HumanErrorKind.timeout,
      429 => HumanErrorKind.rateLimited,
      final int s when s >= 500 && s <= 599 => HumanErrorKind.server,
      _ => null,
    };

/// The localized sentence for [kind]: what happened + the recovery action.
/// Fixed text only — no part of the raw error is ever interpolated.
String humanErrorMessageForKind(AppLocalizations l10n, HumanErrorKind kind) =>
    switch (kind) {
      HumanErrorKind.offline => l10n.humanErrorOffline,
      HumanErrorKind.timeout => l10n.humanErrorTimeout,
      HumanErrorKind.rateLimited => l10n.humanErrorRateLimited,
      HumanErrorKind.blocked => l10n.humanErrorBlocked,
      HumanErrorKind.notFound => l10n.humanErrorNotFound,
      HumanErrorKind.server => l10n.humanErrorServer,
      HumanErrorKind.invalid => l10n.humanErrorInvalid,
      HumanErrorKind.storage => l10n.humanErrorStorage,
      HumanErrorKind.unknown => l10n.humanErrorUnknown,
    };

/// Human, localized, leak-free replacement for `'$e'` in user-facing text.
String humanErrorMessage(AppLocalizations l10n, Object? error) =>
    humanErrorMessageForKind(l10n, classifyHumanError(error));
