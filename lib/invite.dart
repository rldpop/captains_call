import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

/// The page every share links to (`hosting/public/play.html`). It sends people on to the store, so where it
/// leads can change without an app update.
const installLink = 'https://captains-call-83638.web.app/play';

/// What *Invite friends* sends.
const inviteText = "I'm picking my T20 XI in Captain's Call: real players, and you make every call. "
    'Think you can out-captain me?\n$installLink';

/// What a friend gets with a room's [code]: how to join, and where to get the game.
String roomInvite(String code) => "Play Captain's Call with me! Open Play Online → Play with a friend and join "
    'with the code $code\nGet the game: $installLink';

/// Opens the phone's share sheet with [text]. On an iPad it points from the widget of [context].
Future<void> shareText(BuildContext context, String text) async {
  final box = context.findRenderObject() as RenderBox?;
  try {
    await SharePlus.instance.share(ShareParams(
      text: text,
      sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
    ));
  } catch (e) {
    debugPrint('share failed: $e');
  }
}
