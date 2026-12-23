// Moved to core/prefs (RB6 isi ulang 23): LocaleController is a
// hive-backed preference leaf; l10n/eq_haptics_labels importing it
// from core/locale closed the locale<->l10n cycle (the language
// picker in core/locale imports l10n). This shim keeps existing
// locale importers working unchanged; l10n imports prefs directly.
export '../prefs/locale_controller.dart';
