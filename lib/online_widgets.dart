import 'package:flutter/material.dart';

import 'controller.dart';
import 'theme.dart';
import 'widgets.dart';

/// Online: seconds left to make the current choice, with a warning for the last 10.
class TurnTimer extends StatelessWidget {
  final GameController g;
  final String what;
  const TurnTimer(this.g, {required this.what, super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final left = g.turnLeft ?? 0;
    final warn = g.turnWarning;
    final c = warn ? p.red : p.muted;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: warn ? p.red.withOpacity(.16) : p.line.withOpacity(.25),
        border: Border.all(color: warn ? p.red : p.line),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('⏱ ${left}s', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: warn ? p.red : p.text)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  warn ? 'Hurry! Choose $what or it will be picked for you.' : 'Choose $what',
                  style: TextStyle(fontSize: 12, fontWeight: warn ? FontWeight.w800 : FontWeight.w500, color: c),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: left / g.turnTotal,
              minHeight: 4,
              color: warn ? p.red : p.green,
              backgroundColor: p.line.withOpacity(.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Online connection notices: our own connection dropping, the opponent going quiet (with the
/// forfeit countdown), and a match that ended by forfeit before play started.
class OnlineBanner extends StatelessWidget {
  final GameController g;
  const OnlineBanner(this.g, {super.key});

  @override
  Widget build(BuildContext context) {
    if (!g.isOnline) return const SizedBox.shrink();
    final p = context.pal;
    String? text;
    var danger = true;
    if (g.forfeitMsg.isNotEmpty) {
      text = g.forfeitMsg;
      danger = g.forfeitMsg.startsWith('You lost');
    } else if (g.netLost) {
      text = '⚠ Connection lost — reconnecting… If you stay offline for '
          '${GameController.offlineSecs}s you forfeit the match.';
    } else if (g.oppOfflineLeft != null) {
      final n = g.oppOfflineLeft!;
      text = n > 0
          ? '⚠ ${g.oppLabel} lost connection — waiting ${n}s, then they forfeit.'
          : '⚠ ${g.oppLabel} lost connection — claiming the win…';
    }
    if (text == null) return const SizedBox.shrink();
    final c = danger ? p.red : p.green;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: c.withOpacity(.14),
        border: Border.all(color: c.withOpacity(.7)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c)),
          if (g.forfeitNoGame) ...[
            const SizedBox(height: 8),
            PBtn('Back to lobby', g.backToLobby, height: 38, fontSize: 13),
          ],
        ],
      ),
    );
  }
}
