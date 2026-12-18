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
          if (sheet)
            button('Close', Icons.close_rounded)
          else if (action case final a?)
            button(a.tip, a.icon, a.onTap)
          else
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
            SetupBar(title, end: end, color: color, ink: ink, sheet: true),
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

/// A card to choose: the picked one has a line of the page's colour round it. [says] is what a screen reader reads out.
class ChoiceCard extends StatelessWidget {
  final bool on, solid;
  final PageSide side;
  final String says;
  final double height;
  final VoidCallback? onTap;
  final Widget child;

  /// [solid]: the picked card is filled with the page's colour, for small ones.
  const ChoiceCard(
      {super.key,
      required this.on,
      this.solid = false,
      required this.side,
      required this.says,
      required this.height,
      required this.onTap,
      required this.child});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Semantics(
      button: true,
      selected: on,
      label: says,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: on && solid ? side.tile : p.panel2,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(solid ? 10 : 12),
            side: BorderSide(color: on ? side.edge : p.line, width: on ? 2 : 1)),
        child: InkWell(onTap: onTap, child: SizedBox(height: height * largeText(context), child: child)),
      ),
    );
  }
}

/// A stadium to pick: its flag on a tile, its name, what it suits, and its average score.
class StadiumCard extends StatelessWidget {
  final Venue venue;
  final double leaguePar;
  final bool on;

  /// Across the whole sheet, with room for larger words.
  final bool wide;
  final PageSide side;
  final VoidCallback onTap;
  const StadiumCard(this.venue,
      {super.key,
      required this.leaguePar,
      required this.on,
      this.wide = false,
      required this.side,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final (word, icon) = groundSuits(venue, leaguePar);
    final avg = groundAverage(venue), name = groundName(venue);
    final ink = switch (icon) { 'bat' => p.green, 'bowl' => p.bowlMark, _ => p.muted };
    return ChoiceCard(
      on: on,
      side: side,
      says: '$name, $word ground, average score $avg',
      height: 56,
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Ink(
            width: wide ? 50 : 38,
            color: on ? side.tile : quietTile(p),
            child: Center(child: GroundFlag(venue, width: wide ? 30 : 26)),
          ),
          SizedBox(width: wide ? 12 : 7),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                tvFit(tvLabel(name, wide ? tvTitle(20, p.text, 22) : tvTitle(16, p.text, 19))),
                const SizedBox(height: 1),
                tvFit(Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(size: const Size.square(14), painter: FilterIcon(icon, ink, p.panel2)),
                    const SizedBox(width: 4),
                    Text(word, style: tvText(12.5, p.muted, w5, 1.2)),
                  ],
                )),
              ],
            ),
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: wide ? 76 : 40,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                tvFit(Text('$avg', style: tvFigure(wide ? 25 : 22, p.text, wide ? 26 : 23)), Alignment.center),
                tvFit(Text(wide ? 'avg score' : 'avg', style: tvText(12, p.muted, w5, 1.2)), Alignment.center),
              ],
            ),
          ),
          if (!wide) const SizedBox(width: 4),
        ],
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
