// What the Quick Play sheet, the Play Online page and the Daily Challenge share: choosing the match before it starts.
import 'package:flutter/material.dart';

import 'filter_icons.dart';
import 'flags.dart';
import 'models.dart';
import 'stadiums.dart';
import 'theme.dart';
import 'tv_style.dart';

/// A page's own colour, as on its home page plate: green for Quick Play, teal for Play Online, old gold for the Daily
/// Challenge. [on] is the ink on [solid].
class PageSide {
  final Color solid, on, fill, tile, edge;
  PageSide.quick(Pal p)
      : solid = p.batSolid,
        on = Colors.white,
        fill = p.batFill,
        tile = p.batTile,
        edge = p.batEdge;
  PageSide.online(Pal p)
      : solid = p.bowlSolid,
        on = Colors.white,
        fill = p.bowlFill,
        tile = p.bowlTile,
        edge = p.bowlEdge;
  PageSide.daily(Pal p)
      : solid = p.goldSolid,
        on = p.goldInk,
        fill = p.goldFill,
        tile = p.goldSolid,
        edge = p.goldEdge;
}

/// The bar with the page's or the sheet's name, and a few words at its end. A sheet has a ✕ there instead of the arrow.
/// [ink] is the words' colour, and [action] a button of the page's own at the end.
class SetupBar extends StatelessWidget {
  final String title, end;
  final Color color, ink;
  final bool sheet;
  final ({String tip, IconData icon, VoidCallback onTap})? action;
  const SetupBar(this.title,
      {super.key, this.end = '', required this.color, this.ink = Colors.white, this.sheet = false, this.action});

  @override
  Widget build(BuildContext context) {
    Widget button(String tip, IconData icon, [VoidCallback? onTap]) => SizedBox(
          width: 42,
          child: IconButton(
            tooltip: tip,
            padding: EdgeInsets.zero,
            onPressed: onTap ?? () => Navigator.maybePop(context),
            icon: Icon(icon, color: ink),
          ),
        );
    return tvCapText(Container(
      height: (sheet ? 44 : 40) * largeText(context),
      color: color,
      child: Row(
        children: [
          if (sheet) const SizedBox(width: 14) else button('Back', Icons.arrow_back_rounded),
          Semantics(
              header: true, child: tvLabel(title, tvTitle(19, ink, 22).copyWith(letterSpacing: .3))),
          const SizedBox(width: 10),
          Expanded(child: tvFit(Text(end, style: tvText(13, ink, w5, 1.2)), Alignment.centerRight)),
          if (action case final a?) button(a.tip, a.icon, a.onTap),
          if (sheet)
            button('Close', Icons.close_rounded)
          else if (action == null)
            const SizedBox(width: 12),
        ],
      ),
    ));
  }
}

/// A heading between the parts of the page.
class SetupHead extends StatelessWidget {
  final String text;
  const SetupHead(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 2, bottom: 5),
        child: Semantics(header: true, child: tvLabel(text, tvTitle(15, context.pal.text, 18))),
      );
}

/// Opens a sheet with its name on a [color] bar and [children] under it.
Future<T?> showSetupSheet<T>(BuildContext context,
        {required String title,
        String end = '',
        required Color color,
        Color ink = Colors.white,
        ({String tip, IconData icon, VoidCallback onTap})? action,
        required WidgetBuilder builder}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.pal.bg,
      clipBehavior: Clip.antiAlias,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (context) => Padding(
        // above the keyboard
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SetupBar(title, end: end, color: color, ink: ink, sheet: true, action: action),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.paddingOf(context).bottom),
                child: builder(context),
              ),
            ),
          ],
        ),
      ),
    );

/// A plain card with thin lines between its [rows], as the match screen's tables.
class SetupList extends StatelessWidget {
  final List<Widget> rows;
  const SetupList(this.rows, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Material(
      color: p.panel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: const BorderRadius.all(cardRadius), side: BorderSide(color: p.line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) Divider(height: 1, thickness: 1, color: p.line),
            r,
          ],
        ],
      ),
    );
  }
}

/// A row of choices as tabs after a small [label]: the picked one has its words in full colour over a line of the
/// page's colour (picked 2026-12-21).
class SetupTabs extends StatelessWidget {
  final String label;
  final List<SetupTab> tabs;
  const SetupTabs(this.label, this.tabs, {super.key});

  @override
  Widget build(BuildContext context) {
    final k = largeText(context), captions = tabs.any((t) => t.caption.isNotEmpty);
    return SizedBox(
      height: (captions ? 54 : 44) * k,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(width: 12),
          SizedBox(
            width: 50 * k,
            child: Align(
                alignment: Alignment.centerLeft,
                child: tvFit(Text(label, style: tvText(13, context.pal.muted, w5, 1.2)))),
          ),
          for (final t in tabs) Expanded(child: t),
          const SizedBox(width: 6),
        ],
      ),
    );
  }
}

/// One of [SetupTabs]. [says] is what a screen reader reads out.
class SetupTab extends StatelessWidget {
  final String title, caption, says;
  final bool on;
  final PageSide side;
  final VoidCallback onTap;
  const SetupTab(this.title,
      {super.key, this.caption = '', required this.says, required this.on, required this.side, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: on,
      label: says,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    tvFit(Text(title, style: tvTitle(17, on ? p.text : p.muted, 20)), Alignment.center),
                    if (caption.isNotEmpty)
                      tvFit(Text(caption, style: tvText(11.5, p.muted, w5, 1.2)), Alignment.center),
                  ],
                ),
              ),
            ),
            Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                  color: on ? side.solid : Colors.transparent, borderRadius: const BorderRadius.all(Radius.circular(2))),
            ),
          ],
        ),
      ),
    );
  }
}

/// The stadiums as a table: a row each with its flag, name, what it suits and its average first-innings score, and a
/// round mark on the one picked. [title] heads it, with what the figures are over them.
class StadiumList extends StatelessWidget {
  final List<Venue> venues;
  final double leaguePar;
  final Venue? picked;
  final String title;
  final PageSide side;
  final ValueChanged<Venue> onPick;
  const StadiumList(this.venues,
      {super.key,
      required this.leaguePar,
      required this.picked,
      this.title = '',
      required this.side,
      required this.onPick});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 5),
          child: Row(
            children: [
              Expanded(
                  child: title.isEmpty
                      ? const SizedBox()
                      : Semantics(header: true, child: tvLabel(title, tvTitle(15, p.text, 18)))),
              ExcludeSemantics(child: Text('avg 1st innings', style: tvText(11.5, p.muted, w5, 1.2))),
              const SizedBox(width: 42),
            ],
          ),
        ),
        SetupList([
          for (final v in venues)
            StadiumRow(v, leaguePar: leaguePar, on: identical(v, picked), side: side, onTap: () => onPick(v)),
        ]),
      ],
    );
  }
}

/// A stadium in [StadiumList].
class StadiumRow extends StatelessWidget {
  final Venue venue;
  final double leaguePar;
  final bool on;
  final PageSide side;
  final VoidCallback onTap;
  const StadiumRow(this.venue,
      {super.key, required this.leaguePar, required this.on, required this.side, required this.onTap});

  /// What a screen reader reads out.
  String get says {
    final (word, _) = groundSuits(venue, leaguePar);
    return '${groundName(venue)}, $word ground, average score ${groundAverage(venue)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (word, icon) = groundSuits(venue, leaguePar);
    final ink = switch (icon) { 'bat' => p.green, 'bowl' => p.bowlMark, _ => p.muted };
    return Semantics(
      button: true,
      selected: on,
      label: says,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46 * largeText(context),
          child: Row(
            children: [
              const SizedBox(width: 12),
              GroundFlag(venue, width: 22),
              const SizedBox(width: 10),
              Expanded(child: tvFit(tvLabel(groundName(venue), tvTitle(17, p.text, 20)))),
              const SizedBox(width: 6),
              CustomPaint(size: const Size.square(14), painter: FilterIcon(icon, ink, p.panel)),
              const SizedBox(width: 4),
              Text(word, style: tvText(12.5, p.muted, w5, 1.2)),
              const SizedBox(width: 10),
              SizedBox(
                width: 36,
                child: tvFit(Text('${groundAverage(venue)}', style: tvScore(20, p.text, 22)), Alignment.centerRight),
              ),
              const SizedBox(width: 10),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, border: Border.all(color: on ? side.solid : p.line, width: 2)),
                alignment: Alignment.center,
                child: on
                    ? Container(width: 10, height: 10, decoration: BoxDecoration(color: side.solid, shape: BoxShape.circle))
                    : null,
              ),
              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Wankhede" for a featured stadium, else the name in the data without its city.
String groundName(Venue v) => featuredFor(v)?.name ?? v.shortName;

/// The flag of a stadium's country.
class GroundFlag extends StatelessWidget {
  final Venue venue;
  final double width;
  const GroundFlag(this.venue, {super.key, required this.width});
  @override
  Widget build(BuildContext context) {
    final c = countryByName(featuredFor(venue)?.country ?? '');
    return c == null ? Icon(Icons.stadium_outlined, size: width, color: context.pal.text) : CountryFlag(c, width: width);
  }
}

/// A line of the small table on top of a *How it works* sheet: its [name], then the [cells]. [head] tints the first one.
class RuleLine extends StatelessWidget {
  final String name;
  final List<String> cells;
  final Color? head;
  const RuleLine(this.name, this.cells, {super.key, this.head});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      height: (head == null ? 38 : 32) * largeText(context),
      color: head,
      child: Row(children: [
        const SizedBox(width: 12),
        SizedBox(width: 84, child: tvFit(Text(name, style: tvText(14, p.text, w5, 1.2)))),
        for (final c in cells) Expanded(child: tvFit(Text(c, style: tvText(15, p.text, w7, 1.2)), Alignment.center)),
        const SizedBox(width: 4),
      ]),
    );
  }
}

/// One rule in a *How it works* sheet: a small [mark], the rule and a line more about it, under a thin line.
class RuleRow extends StatelessWidget {
  final Widget mark;
  final String title, more;
  const RuleRow(this.mark, this.title, this.more, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Container(
      height: 54 * largeText(context),
      foregroundDecoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Container(width: 54, alignment: Alignment.center, child: tvFit(mark, Alignment.center)),
          ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tvFit(tvLabel(title, tvTitle(17, p.text, 20))),
                const SizedBox(height: 1),
                tvFit(Text(more, style: tvText(13, p.muted, w5, 1.2))),
              ],
            ),
          ),
          const SizedBox(width: 10),
        ],
      ),
    );
  }
}
