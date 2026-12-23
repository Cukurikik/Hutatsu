import 'package:flutter/services.dart';

/// Swift bridge channel for Keychain, Bonjour, QR scanning and the
/// native player. Single source of truth for the channel name:
/// AppleCompanion.native aliases this constant, and core code
/// (metered download gate) uses it directly instead of importing
/// features/companion.
const MethodChannel appleCompanionChannel =
    MethodChannel('hutatsu/apple_companion');
