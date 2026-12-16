import 'package:flutter/material.dart';

import 'club.dart';
import 'match_awards.dart';
import 'settings.dart';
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
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: p.panel,
          border: Border.all(color: p.sixLine, width: 1.5),
          borderRadius: BorderRadius.circular(14),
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
                      Text('CLUB PURSE',
                          style: TextStyle(fontSize: 11, letterSpacing: .8, fontWeight: FontWeight.w800, color: p.muted)),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(fmtMoney(shown),
                            maxLines: 1,
                            style: TextStyle(fontSize: 24, height: 1.2, fontWeight: FontWeight.w900, color: p.text)),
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
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: p.sixBg, borderRadius: BorderRadius.circular(20)),
                          child: Text('+${fmtMoney(widget.amount)}',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: p.sixFg)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(widget.won ? 'Win reward' : 'Match reward',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: p.muted)),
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
