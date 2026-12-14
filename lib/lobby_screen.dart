import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'club.dart';
import 'controller.dart';
import 'home_batter.dart';
import 'models.dart';
import 'stadiums.dart';
import 'theme.dart';
import 'screens/app_menu.dart';
import 'screens/online_lobby_screen.dart';
import 'screens/tournament_screen.dart';
import 'screens/vs_system_screen.dart';
import 'widgets.dart';

/// What the Play Online card says under its title.
String _onlineSubtitle(GameController g) {
  if (!g.onlineAvailable) return 'Not available on this device';
  if (!g.clubReady) return 'Sign in · My Club · Transfer Market';
  final c = g.clubOrNull;
  if (c == null) return g.clubBusy ? 'Loading your club…' : 'My Club · Transfer Market';
  return 'My Club · ${c.squad.length} players · ${fmtMoney(g.wallet.balance)}';
}

/// What the Tournament card says under its title.
String _tourSubtitle(GameController g) {
  if (!g.onlineAvailable) return 'Not available on this device';
  final t = g.tournament;
  if (!g.clubReady) return '0 of 3 challenges completed'; // signed out
  if (t == null) return g.tourBusy ? 'Loading today’s challenges…' : '3 challenges a day';
  if (t.champion) return 'Champion today! New challenges at midnight';
  if (t.out) return 'Run over for today · new challenges at midnight';
  return '${t.stage} of ${t.challenges.length} challenges completed';
}

/// Home: Quick Play, Daily Challenge or Play Online; each opens its own page.
/// The ☰ menu has Profile, the theme, How to play and sign in / out.
class LobbyScreen extends StatefulWidget {
  final ThemeController themeCtl;
  const LobbyScreen({super.key, required this.themeCtl});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  @override
  void initState() {
    super.initState();
    // Signed in from an earlier launch: fetch the club so the Play Online card can show the balance, and
    // today's tournament so the Daily Challenge card shows how far the run has got. Home opens again after
    // every match, so the tournament is fetched again then too.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final g = GameScope.of(context);
      if (g.clubReady && g.clubOrNull == null && !g.clubBusy) g.loadClub();
      if (g.clubReady && !g.tourBusy) g.loadTournament();
    });
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final light = context.pal.bg.computeLuminance() >= .5;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // status-bar icons that read on the grass: light on the dark ground, dark on the pale one
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: light ? _PitchPainter.farPale : _PitchPainter.farGreen,
        drawer: AppMenu(themeCtl: widget.themeCtl),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // the ground stays put while the cards scroll over it
            RepaintBoundary(child: CustomPaint(painter: _PitchPainter(light: light, creases: false))),
            CustomScrollView(
              slivers: [
                SliverPadding(padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 12)),
                SliverToBoxAdapter(
                    child: Narrow(
                  max: 720,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const _HomeHeader(),
                        const SizedBox(height: 26),
                        _MenuCard(
                          icon: Icons.sports_cricket,
                          title: 'Quick Play',
                          subtitle: 'Pick an era · ₹100 Cr purse',
                          onTap: () => _open(const VsSystemScreen()),
                        ),
                        const SizedBox(height: 14),
                        _MenuCard(
                          icon: Icons.emoji_events_outlined,
                          title: 'Daily Challenge',
                          subtitle: _tourSubtitle(g),
                          onTap: g.onlineAvailable ? () => _open(const TournamentScreen()) : null,
                        ),
                        const SizedBox(height: 14),
                        _MenuCard(
                          icon: Icons.public,
                          title: 'Play Online',
                          subtitle: _onlineSubtitle(g),
                          onTap: g.onlineAvailable ? () => _open(const OnlineLobbyScreen()) : null,
                        ),
                      ],
                    ),
                  ),
                )),
                // the batter on the grass below the cards, never under their frosted glass; on a short
                // screen he scrolls up with them
                SliverFillRemaining(
                  hasScrollBody: false,
                  // at least 260 tall (a fixed height answers the sliver's size query without asking the
                  // batter, which lays out to whatever space it gets)
                  child: SizedBox(
                    height: 260,
                    child: HomeBatter(light: light, bottomInset: MediaQuery.paddingOf(context).bottom),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The top of the home page, on the grass: the menu button (stumps lying flat, like ☰), the brand and the
/// tagline.
class _HomeHeader extends StatelessWidget {
  const _HomeHeader();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final light = p.bg.computeLuminance() >= .5;
    final ink = light ? p.text : Colors.white;
    return Column(
      children: [
        Row(
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Builder(
                builder: (context) => IconButton(
                  tooltip: 'Menu',
                  // a 34 px frosted circle at the left of its 44 px tap area, so the title keeps clear of it
                  style: IconButton.styleFrom(alignment: Alignment.centerLeft, padding: EdgeInsets.zero),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: ink.withValues(alpha: .18)),
                    child: CustomPaint(painter: _StumpsMenuPainter(ink)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: _BrandHeader(onGrass: !light),
              ),
            ),
            const SizedBox(width: 44),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Pick your XI, make the calls and outthink your opponent',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: ink.withValues(alpha: .9),
            fontWeight: FontWeight.w600,
            shadows: light ? null : const [Shadow(color: Color(0x80000000), blurRadius: 6)],
          ),
        ),
      ],
    );
  }
}

/// The home page's background, the whole screen: a mown outfield seen from behind the bowler's arm, the
/// stripes narrowing toward the far boundary, and the pitch down the middle with its creases at the
/// bottom edge. The same in the light and the dark theme.
class _PitchPainter extends CustomPainter {
  /// The light theme's pale ground instead of the deep green one.
  final bool light;

  /// The creases at the bottom edge; off when the batter draws his own.
  final bool creases;
  const _PitchPainter({this.light = false, this.creases = true});

  /// The far end of the light theme's pale ground.
  static const farPale = Color(0xFFD3E6D9);

  /// The far end of the ground, also the page colour behind it (overscroll, the drawer's edge).
  static const farGreen = Color(0xFF0B3D24);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    // the outfield: deep green, a little lighter toward the viewer
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: light
              ? const [farPale, Color(0xFFE2EFE6), Color(0xFFEDF6F0)]
              : const [farGreen, Color(0xFF14653A), Color(0xFF1B7A45)],
          stops: [0, .55, 1],
        ).createShader(rect),
    );

    // mown stripes in perspective: each band is wide at the bottom and narrows toward a vanishing point
    // above the top edge
    const bands = 11;
    final vanish = Offset(w / 2, -h * .9);
    final stripe = Paint()..color = light ? farGreen.withValues(alpha: .045) : Colors.white.withValues(alpha: .06);
    double xAt(double xBottom, double y) => vanish.dx + (xBottom - vanish.dx) * (y - vanish.dy) / (h - vanish.dy);
    final bw = w * 1.6 / bands;
    for (var i = 0; i < bands; i += 2) {
      final x0 = -w * .3 + i * bw, x1 = x0 + bw;
      canvas.drawPath(
        Path()
          ..moveTo(x0, h)
          ..lineTo(x1, h)
          ..lineTo(xAt(x1, 0), 0)
          ..lineTo(xAt(x0, 0), 0)
          ..close(),
        stripe,
      );
    }

    // the pitch: a worn strip down the middle, fading out toward the far end, with the popping crease
    // and return creases at the bottom edge
    final pw = math.min(w * .2, 110.0);
    final far = h * .12;
    final pitch = Path()
      ..moveTo(w / 2 - pw / 2, h)
      ..lineTo(w / 2 + pw / 2, h)
      ..lineTo(xAt(w / 2 + pw / 2, far), far)
      ..lineTo(xAt(w / 2 - pw / 2, far), far)
      ..close();
    canvas.drawPath(
      pitch,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFFD8C08A).withValues(alpha: 0), const Color(0xFFD8C08A).withValues(alpha: light ? .5 : .28)],
        ).createShader(Rect.fromLTRB(0, far, w, h)),
    );
    if (creases) _creases(canvas, w, h, pw, xAt);

    // a soft vignette so the edges fall away: an ellipse the shape of the screen (drawn as a circle in a
    // square, then stretched to the full height)
    canvas.save();
    canvas.scale(1, h / w);
    final sq = Rect.fromLTWH(0, 0, w, w);
    canvas.drawRect(
      sq,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, -.1),
          radius: .78,
          colors: [Colors.transparent, light ? farGreen.withValues(alpha: .12) : Colors.black.withValues(alpha: .42)],
          stops: const [.6, 1],
        ).createShader(sq),
    );
    canvas.restore();
  }

  void _creases(Canvas canvas, double w, double h, double pw, double Function(double, double) xAt) {
    final crease = Paint()
      ..color = light ? farGreen.withValues(alpha: .22) : Colors.white.withValues(alpha: .32)
      ..strokeWidth = 1.6;
    final cy = h * .955;
    canvas.drawLine(Offset(xAt(w / 2 - pw * .85, cy), cy), Offset(xAt(w / 2 + pw * .85, cy), cy), crease);
    for (final sx in [-pw * .5, pw * .5]) {
      canvas.drawLine(Offset(xAt(w / 2 + sx, h * .93), h * .93), Offset(xAt(w / 2 + sx, h), h), crease);
    }
  }

  @override
  bool shouldRepaint(_PitchPainter old) => old.light != light || old.creases != creases;
}

/// The menu icon: three stumps turned on their side like the lines of ☰, the bail standing down the left.
/// The logo's stumps (assets/icon/app_icon.svg) turned 90° left, on a 34 px circle.
class _StumpsMenuPainter extends CustomPainter {
  final Color color;
  const _StumpsMenuPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final paint = Paint()..color = color;
    const gap = 5.0, thick = 2.4, bail = 1.8, left = -8.0, right = 8.0;
    for (final k in [-1, 0, 1]) {
      final y = c.dy + k * gap;
      canvas.drawRRect(
        RRect.fromLTRBR(c.dx + left + 2.6, y - thick / 2, c.dx + right, y + thick / 2, const Radius.circular(.8)),
        paint,
      );
    }
    const reach = gap + thick / 2 + .3;
    canvas.drawRRect(
      RRect.fromLTRBR(c.dx + left, c.dy - reach, c.dx + left + bail, c.dy + reach, const Radius.circular(.9)),
      paint,
    );
  }

  @override
  bool shouldRepaint(_StumpsMenuPainter old) => old.color != color;
}

/// The "CAPTAIN'S CALL" title with a gold C, as on the splash, over "T20 STRATEGY" between two gold
/// rules. No logo: the player has just seen it on the launcher and the splash.
class _BrandHeader extends StatelessWidget {
  /// Drawn on the home page's grass: white and bright gold whatever the theme.
  final bool onGrass;
  const _BrandHeader({this.onGrass = false});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = onGrass || p.bg.computeLuminance() < .5;
    final gold = dark ? const Color(0xFFFBBF24) : const Color(0xFFB27C00);
    final ink = onGrass ? Colors.white : p.text;
    final sub = onGrass ? Colors.white.withValues(alpha: .75) : p.muted;
    const title = TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: .8, height: 1);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'C', style: title.copyWith(color: gold)),
              TextSpan(text: 'APTAIN’S CALL', style: title.copyWith(color: ink)),
            ]),
            semanticsLabel: 'Captain’s Call',
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 18, height: 2, color: gold),
              const SizedBox(width: 8),
              // letterSpacing also trails the last letter, so a matching gap on the left keeps it centred
              Padding(
                padding: const EdgeInsets.only(left: 3),
                child: Text(
                  'T20 STRATEGY',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 3, color: sub),
                ),
              ),
              const SizedBox(width: 5),
              Container(width: 18, height: 2, color: gold),
            ],
          ),
        ],
      ),
    );
  }
}

/// A home-page row: frosted dark glass over the grass, so the stripes show through but the text stays
/// readable. A gold icon on a tinted square, the title and subtitle, and a chevron. Greyed out when [onTap]
/// is null.
class _MenuCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  const _MenuCard({required this.icon, required this.title, required this.onTap, this.subtitle});
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(20);
    final p = context.pal;
    final light = p.bg.computeLuminance() >= .5;
    return Opacity(
      opacity: onTap == null ? .5 : 1,
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Material(
            // frosted glass: dark over the deep green, white over the pale ground
            color: light ? Colors.white.withValues(alpha: .7) : const Color(0xFF061E12).withValues(alpha: .47),
            shape: RoundedRectangleBorder(
              borderRadius: radius,
              side: BorderSide(
                  color: light ? groundGreen.withValues(alpha: .18) : Colors.white.withValues(alpha: .27), width: 1.2),
            ),
            child: InkWell(
              onTap: onTap,
              splashColor: (light ? groundGreen : Colors.white).withValues(alpha: .12),
              highlightColor: (light ? groundGreen : Colors.white).withValues(alpha: .06),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 12, 18),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: light ? groundGreen.withValues(alpha: .1) : Colors.white.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      // the brand's gold, as in "CALL": bright on the grass, deeper on the pale ground
                      child: Icon(icon, size: 30, color: light ? const Color(0xFFB27C00) : const Color(0xFFFBBF24)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 18, fontWeight: FontWeight.w800, color: light ? p.text : Colors.white)),
                          if (subtitle != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(subtitle!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: light ? p.muted : Colors.white.withValues(alpha: .8),
                                      fontWeight: FontWeight.w600)),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right,
                        color: light ? p.muted : Colors.white.withValues(alpha: .7)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Match length: 20 or 5 overs per innings, as two cards. Shared by the Quick Play and Play Online
/// pages, so both show the same choice. [enabled] false greys it out (e.g. while searching online).
class OversPicker extends StatelessWidget {
  final GameController g;
  final bool enabled;
  const OversPicker(this.g, {super.key, this.enabled = true});
  static const _options = [(20, 'Full T20'), (5, 'Quick match')];
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      children: [
        for (var i = 0; i < _options.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: g.overs == _options[i].$1,
              child: GestureDetector(
                onTap: enabled ? () => g.setOvers(_options[i].$1) : null,
                child: Opacity(
                  opacity: enabled ? 1 : .5,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                    decoration: BoxDecoration(
                      color: g.overs == _options[i].$1 ? p.green.withOpacity(.14) : p.panel2,
                      border: Border.all(color: g.overs == _options[i].$1 ? p.green : p.line, width: 1.5),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text('${_options[i].$1} overs',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(_options[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11, color: p.muted)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Era cards for Quick Play; the selected era's player data is used.
class EraPicker extends StatelessWidget {
  final GameController g;
  const EraPicker(this.g, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Row(
      children: [
        for (var i = 0; i < eras.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: GestureDetector(
              onTap: () => g.setEra(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                decoration: BoxDecoration(
                  color: g.eraIdx == i ? p.green.withOpacity(.14) : p.panel2,
                  border: Border.all(color: g.eraIdx == i ? p.green : p.line, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(eras[i].label, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(height: 2),
                    Text(eras[i].sub,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: p.muted)),
                    Text('${g.eraWorlds[i].players.length} players',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: p.muted)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Horizontal stadium cards (par, innings averages, batting/bowling tag).
class StadiumPicker extends StatefulWidget {
  final List<Venue> venues;
  final double leaguePar;
  final int selected;
  final ValueChanged<int> onSelect;
  const StadiumPicker({
    super.key,
    required this.venues,
    required this.leaguePar,
    required this.selected,
    required this.onSelect,
  });
  @override
  State<StadiumPicker> createState() => _StadiumPickerState();
}

class _StadiumPickerState extends State<StadiumPicker> {
  final _sc = ScrollController();
  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  late List<int> _shown;

  @override
  void initState() {
    super.initState();
    _shown = featuredVenueIndices(widget.venues);
  }

  @override
  void didUpdateWidget(StadiumPicker old) {
    super.didUpdateWidget(old);
    if (!identical(old.venues, widget.venues)) _shown = featuredVenueIndices(widget.venues);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final venues = widget.venues;
    final lp = widget.leaguePar;
    // The selection is an index into the full venue list (the server uses it too); if it
    // points at a ground that isn't shown, move it to the first shown one.
    if (_shown.isNotEmpty && !_shown.contains(widget.selected)) {
      final first = _shown.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_shown.contains(widget.selected)) widget.onSelect(first);
      });
    }
    return SizedBox(
      height: 158,
      child: ListView.separated(
        controller: _sc,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
        itemCount: _shown.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, k) {
          final i = _shown[k];
          final v = venues[i];
          final sel = widget.selected == i;
          final feat = featuredFor(v);
          final country = feat?.country ?? v.city;
          final img = feat?.image;
          // Average first-innings score at this ground (par when there is no history).
          final avg = (v.avgFirst > 0 ? v.avgFirst : v.par).round();
          final tag =
              v.par >= lp + 6 ? ['Batting', 'bat'] : (v.par <= lp - 6 ? ['Bowling', 'bowl'] : ['Balanced', 'bal']);
          final tagColor = tag[1] == 'bat'
              ? const Color(0xFFC0662B)
              : (tag[1] == 'bowl' ? const Color(0xFF3A6FB0) : const Color(0xFF5B7A6A));
          return GestureDetector(
            onTap: () => widget.onSelect(i),
            child: Container(
              width: 160,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: sel ? p.green.withOpacity(.14) : p.panel2,
                border: Border.all(color: sel ? p.green : p.line, width: 1.5),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 72,
                    child: Stack(fit: StackFit.expand, children: [
                      img == null
                          ? _StadiumPlaceholder(tagColor)
                          : Image.network(
                              img,
                              fit: BoxFit.cover,
                              loadingBuilder: (_, child, prog) => prog == null ? child : _StadiumPlaceholder(tagColor),
                              errorBuilder: (_, __, ___) => _StadiumPlaceholder(tagColor),
                            ),
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: Colors.black.withOpacity(.55), borderRadius: BorderRadius.circular(99)),
                          child: Text(country,
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                        ),
                      ),
                    ]),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 32,
                            child: Text(v.shortName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, height: 1.2)),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Row(
                                crossAxisAlignment: CrossAxisAlignment.baseline,
                                textBaseline: TextBaseline.alphabetic,
                                children: [
                                  Text('$avg', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                                  const SizedBox(width: 5),
                                  Text('AVG SCORE',
                                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: p.muted)),
                                ]),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Shown while a stadium photo loads, if it fails, or when there is none.
class _StadiumPlaceholder extends StatelessWidget {
  final Color color;
  const _StadiumPlaceholder(this.color);
  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [color.withOpacity(.85), const Color(0xFF1F4D36)],
          ),
        ),
        child: const Center(child: Icon(Icons.stadium_outlined, color: Colors.white70, size: 30)),
      );
}
