import 'package:flutter/material.dart';

import 'club.dart';
import 'match_awards.dart';
import 'player_plate.dart' show tvCard;
import 'settings.dart';
import 'stat_table.dart';
import 'theme.dart';
import 'tv_style.dart';

/// The player of the match: a plain card with a small gold star.
class PotmCard extends StatelessWidget {
  final String name, team, figures, reason;
  const PotmCard({super.key, required this.name, required this.team, required this.figures, required this.reason});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return tvCard(
      p,
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(team.isEmpty ? 'Player of the match' : 'Player of the match · $team',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: tvText(13.5, p.muted, w5, 1.3)),
                ),
                const SizedBox(width: 8),
                Icon(Icons.star_rounded, size: 19, color: p.sixLine),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Expanded(child: tvFit(Text(name, style: tvTitle(22, p.text, 24)))),
                const SizedBox(width: 10),
                Flexible(child: tvFit(Text(figures, style: tvText(18, p.text, w7, 1.25)), Alignment.centerRight)),
              ],
            ),
            const SizedBox(height: 3),
            Text(reason, style: tvText(13.5, p.muted, w5, 1.35)),
          ],
        ),
      ),
    );
  }
}

/// The money an online match paid, dropping into the club purse: the amount slides into the purse with a few coins
/// while the balance counts up to its new figure. Still from the start when animations are reduced.
class PurseCredit extends StatefulWidget {
  final double from, amount; // ₹ Cr
  final bool won;
  const PurseCredit({super.key, required this.from, required this.amount, required this.won});

  @override
  State<PurseCredit> createState() => _PurseCreditState();
}

class _PurseCreditState extends State<PurseCredit> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.isAnimating || _c.isCompleted) return;
    AppSettings.calm(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// How far the step that runs from [a] to [b] of the whole has come.
  double _step(double a, double b, [Curve curve = Curves.easeInOut]) =>
      curve.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final gold = Theme.of(context).brightness == Brightness.dark ? p.sixLine : p.orange;
    final total = widget.from + widget.amount;
    return Semantics(
      label: '${fmtMoney(widget.amount)} added to your club purse. Balance ${fmtMoney(total)}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: p.panel,
          border: Border.all(color: p.line),
          borderRadius: const BorderRadius.all(cardRadius),
        ),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            // whole lakhs, so the figure never shows odd decimals on the way
            final shown = ((widget.from + widget.amount * _step(.4, .9)) * 100).round() / 100;
            final bump = _step(.4, .55) * (1 - _step(.55, .7));
            return Row(
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: 1 + .18 * bump,
                        child: Icon(Icons.account_balance_wallet_rounded, size: 34, color: gold),
                      ),
                      for (var i = 0; i < 4; i++) _coin(i, p),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Club purse', style: tvText(13.5, p.muted, w5, 1.3)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(fmtMoney(shown),
                            maxLines: 1,
                            style: tvScore(31, p.text, 34)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Transform.translate(
                      offset: Offset(24 * (1 - _step(0, .2, Curves.easeOut)), 0),
                      child: Opacity(
                        opacity: _step(0, .2),
                        child: Text('+${fmtMoney(widget.amount)}', style: tvText(17.5, p.lime, w7, 1.25)),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(widget.won ? 'Win reward' : 'Match reward',
                        style: tvText(13, p.muted, w5, 1.3)),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// One of the coins that fall into the purse, one after another.
  Widget _coin(int i, Pal p) {
    final t = _step(.15 + i * .09, .42 + i * .09, Curves.easeIn);
    if (t <= 0 || t >= 1) return const SizedBox.shrink();
    return Transform.translate(
      offset: Offset((i.isEven ? 1 : -1) * (6.0 + 2 * i) * (1 - t), -34 * (1 - t)),
      child: Opacity(
        opacity: (t * 4).clamp(0.0, 1.0),
        child: Container(
          width: 15,
          height: 15,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: p.sixBg, shape: BoxShape.circle, border: Border.all(color: p.sixFg.withValues(alpha: .5))),
          child: Text('₹', style: TextStyle(fontSize: 9, height: 1, fontWeight: FontWeight.w900, color: p.sixFg)),
        ),
      ),
    );
  }
}

/// The match's key moments as a plain list: an icon, the title with when it happened, then the text with the players'
/// [names] shortened.
class KeyMomentsCard extends StatelessWidget {
  final List<KeyMoment> moments;
  final ShortNames names;
  const KeyMomentsCard(this.moments, {super.key, required this.names});

  /// A moment's icon by its emoji, which tournament results are stored with.
  static IconData _icon(String emoji) => switch (emoji) {
        '💥' => Icons.bolt_rounded,
        '🏁' => Icons.sports_score_rounded,
        '🎯' => Icons.track_changes_rounded,
        '🤝' => Icons.handshake_outlined,
        _ => Icons.swap_vert_rounded, // the turning wicket
      };

  /// "Over 17 · 2nd innings" for "Ov 17 · 2nd inns".
  static String when(String tag) => tag.replaceFirst('Ov ', 'Over ').replaceFirst(RegExp(r'inns$'), 'innings');

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return ResultList('Key moments', [
      for (final m in moments)
        ResultRow(
          icon: _icon(m.icon),
          color: p.muted,
          title: m.title,
          end: when(m.tag),
          text: names.within(m.text),
        ),
    ]);
  }
}

/// A plain card of the result and the captain's report: its title, then rows with a thin line over each.
class ResultList extends StatelessWidget {
  final String title;
  final Widget? end;
  final List<Widget> rows;
  const ResultList(this.title, this.rows, {super.key, this.end});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return tvCard(
      p,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 9),
            child: Row(
              children: [
                Expanded(child: Semantics(header: true, child: tvFit(Text(title, style: tvTitle(19, p.text, 22))))),
                if (end case final e?) ...[const SizedBox(width: 8), e],
              ],
            ),
          ),
          for (final r in rows)
            DecoratedBox(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: r),
            ),
        ],
      ),
    );
  }
}

/// A row of a [ResultList]: an icon, a title with a few words at its [end], and the [text] under it, then a smaller
/// [note]. With [names], the players' names in the text are short and stand out.
class ResultRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title, end, text, note;
  final ShortNames? names;
  const ResultRow(
      {super.key,
      required this.icon,
      required this.color,
      required this.title,
      this.end = '',
      required this.text,
      this.note = '',
      this.names});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Flexible(flex: 4, child: tvFit(Text(title, style: tvText(15, p.text, FontWeight.w600, 1.3)))),
                    if (end.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                          flex: 5,
                          child: tvFit(Text(end, style: tvText(13, p.muted, w5, 1.3)), Alignment.centerRight)),
                    ],
                  ],
                ),
                const SizedBox(height: 1),
                Text.rich(
                    TextSpan(
                        children: names?.spans(text, TextStyle(color: p.text, fontWeight: FontWeight.w700)) ??
                            [TextSpan(text: text)]),
                    style: tvText(14.5, p.muted, w5, 1.35)),
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(note, style: tvText(12.5, p.muted, w5, 1.3)),
                ],
              ],
            ),
          ),
        ],
      ),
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
