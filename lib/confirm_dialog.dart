import 'dart:io' show Platform;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Plain yes/no and OK popups drawn by the phone itself: Android's own AlertDialog (in the maker's
/// DeviceDefault style) and iOS's UIAlertController. The native side lives in `MainActivity.kt` and
/// `AppDelegate.swift`. Anywhere the channel is missing (tests, desktop), Flutter's adaptive dialog
/// stands in.
const _channel = MethodChannel('captains_call/dialog');

/// Widget tests have no native side, so they get the Flutter dialog straight away.
bool get _hasNative =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS) &&
    !Platform.environment.containsKey('FLUTTER_TEST');

/// Asks a question with [cancel] and [confirm] buttons. True only when [confirm] is tapped; back,
/// tapping outside or [cancel] give false. [destructive] colours the confirm button red.
Future<bool> confirmNative(
  BuildContext context, {
  required String title,
  String? message,
  required String confirm,
  String cancel = 'Cancel',
  bool destructive = false,
}) async {
  final r = await _show(context, title: title, message: message, confirm: confirm, cancel: cancel, destructive: destructive);
  return r == true;
}

/// Shows a message with a single [ok] button.
Future<void> alertNative(BuildContext context, {required String title, String? message, String ok = 'OK'}) =>
    _show(context, title: title, message: message, confirm: ok);

Future<bool?> _show(
  BuildContext context, {
  required String title,
  String? message,
  required String confirm,
  String? cancel,
  bool destructive = false,
}) async {
  if (_hasNative) {
    try {
      return await _channel.invokeMethod<bool>('show', {
        'title': title,
        'message': message,
        'confirm': confirm,
        'cancel': cancel,
        'destructive': destructive,
        'dark': Theme.of(context).brightness == Brightness.dark,
      });
    } on MissingPluginException {
      // Fall through to the Flutter dialog.
    } on PlatformException {
      // Fall through to the Flutter dialog.
    }
    if (!context.mounted) return null;
  }
  return showAdaptiveDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (c) {
      final ios = Theme.of(c).platform == TargetPlatform.iOS || Theme.of(c).platform == TargetPlatform.macOS;
      Widget action(String label, bool value, {bool primary = false}) {
        final red = primary && destructive ? Colors.red.shade700 : null;
        return ios
            ? CupertinoDialogAction(
                isDefaultAction: primary,
                isDestructiveAction: primary && destructive,
                onPressed: () => Navigator.pop(c, value),
                child: Text(label),
              )
            : TextButton(
                style: red == null ? null : TextButton.styleFrom(foregroundColor: red),
                onPressed: () => Navigator.pop(c, value),
                child: Text(label),
              );
      }

      return AlertDialog.adaptive(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          if (cancel != null) action(cancel, false),
          action(confirm, true, primary: true),
        ],
      );
    },
  );
}
