import 'package:flutter/material.dart';

import 'theme.dart';

/// Every yes/no and OK popup in the app: a coloured title band with an icon over the message and the
/// buttons. The band is the app bars' green with a gold line, or red when the action is a risky one.

/// The band of a risky action, also on the match's Go for it popup.
const riskBand = Color(0xFFA3182E);

/// Asks a question with [cancel] and [confirm] buttons. True only when [confirm] is tapped; back,
/// tapping outside or [cancel] give false. [destructive] turns the band and the confirm button red.
Future<bool> confirmDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? message,
  required String confirm,
  String cancel = 'Cancel',
  bool destructive = false,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => _BandDialog(
      icon: icon,
      title: title,
      message: message,
      confirm: confirm,
      cancel: cancel,
      destructive: destructive,
    ),
  );
  return r == true;
}

/// Shows a message with a single [ok] button.
Future<void> alertDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? message,
  String ok = 'OK',
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => _BandDialog(icon: icon, title: title, message: message, confirm: ok),
    );

class _BandDialog extends StatelessWidget {
  final IconData icon;
  final String title, confirm;
  final String? message, cancel;
  final bool destructive;
  const _BandDialog({
    required this.icon,
    required this.title,
    required this.confirm,
    this.message,
    this.cancel,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Dialog(
      backgroundColor: p.panel,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: p.line)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              decoration: BoxDecoration(
                color: destructive ? riskBand : groundGreen,
                border: destructive ? null : const Border(bottom: BorderSide(color: bandGold, width: 3)),
              ),
              child: Row(children: [
                Icon(icon, size: 24, color: destructive ? Colors.white : bandGold),
                const SizedBox(width: 11),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 18, height: 1.25, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ),
                ),
              ]),
            ),
            // a long message (or a large text size) scrolls; the buttons stay in view
            if (message != null)
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                  child: Text(message!, style: TextStyle(fontSize: 14.5, height: 1.45, color: p.muted)),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: Row(children: [
                if (cancel != null) ...[
                  Expanded(child: _button(context, cancel!, false, p.panel2, p.text, side: BorderSide(color: p.line))),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: destructive
                      ? _button(context, confirm, true, p.red,
                          Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2A060D) : Colors.white)
                      : _button(context, confirm, true, p.green, p.onGreen),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _button(BuildContext context, String label, bool value, Color bg, Color fg, {BorderSide? side}) => FilledButton(
        onPressed: () => Navigator.pop(context, value),
        style: FilledButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: side ?? BorderSide.none),
          textStyle: const TextStyle(fontFamily: textFont, fontSize: 15, fontWeight: FontWeight.w700),
        ),
        // shrinks rather than cuts a long label
        child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
      );
}
