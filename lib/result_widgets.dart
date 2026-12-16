import 'package:flutter/material.dart';

import 'match_awards.dart';
import 'theme.dart';
import 'widgets.dart';

/// The gold player-of-the-match card of the result panel, with the player's avatar when given.
class PotmCard extends StatelessWidget {
  final String name, team, figures, reason;
  final Widget? avatar;
  const PotmCard(
      {super.key, required this.name, required this.team, required this.figures, required this.reason, this.avatar});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    // Gold on a solid card: a see-through gold fill turns khaki over the dark green.
    final dark = Theme.of(context).brightness == Brightness.dark;
    final gold = dark ? p.sixLine : p.orange;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.panel,
        border: Border.all(color: p.sixLine, width: 1.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (avatar != null) ...[avatar!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(team.isEmpty ? '⭐ PLAYER OF THE MATCH' : '⭐ PLAYER OF THE MATCH · ${team.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, letterSpacing: .8, fontWeight: FontWeight.w800, color: gold)),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 8),
                    Text(figures, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: gold)),
                  ],
                ),
                const SizedBox(height: 4),
                Text(reason, style: TextStyle(fontSize: 12.5, height: 1.3, color: p.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Key moments" as a short timeline: an icon on a thin line, the title with when it happened, then
/// the text. Nothing when there are none.
class KeyMomentsList extends StatelessWidget {
  final List<KeyMoment> moments;
  const KeyMomentsList(this.moments, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    if (moments.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SmallLabel('Key moments'),
        const SizedBox(height: 8),
        for (var i = 0; i < moments.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 30,
                  child: Column(
                    children: [
                      Text(moments[i].icon, style: const TextStyle(fontSize: 17)),
                      if (i < moments.length - 1)
                        Expanded(
                          child: Container(
                            width: 1.5,
                            margin: const EdgeInsets.symmetric(vertical: 3),
                            color: p.muted.withValues(alpha: .45),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < moments.length - 1 ? 12 : 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(moments[i].title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                            if (moments[i].tag.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(color: p.panel2, borderRadius: BorderRadius.circular(6)),
                                child: Text(moments[i].tag,
                                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.muted)),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(moments[i].text, style: TextStyle(fontSize: 13, height: 1.35, color: p.muted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A result title split for the headline: "Harbour Titans" over "won by 5 wickets". A title without
/// "won by" (a tie, a forfeit) stays whole as the headline.
({String team, String margin}) splitResultTitle(String title) {
  final i = title.indexOf(' won by ');
  if (i <= 0) return (team: '', margin: title);
  return (team: title.substring(0, i), margin: title.substring(i + 1));
}

/// The result detail without the "Final scores: …" sentence the score box already shows.
String shortResultDetail(String detail) {
  final i = detail.indexOf(' Final scores:');
  return (i < 0 ? detail : detail.substring(0, i)).trim();
}
