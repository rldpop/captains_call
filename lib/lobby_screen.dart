import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'club.dart';
import 'controller.dart';
import 'engine.dart' show teamBudget;
import 'home_batter.dart';
import 'home_captain.dart';
import 'settings.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'screens/app_menu.dart';
import 'screens/online_lobby_screen.dart';
import 'screens/tournament_screen.dart';
import 'screens/vs_system_screen.dart';
import 'widgets.dart';

/// What a home card says: a line over its title, and a figure with its unit in the block at the end.
typedef _Say = ({String line, String figure, String unit});

_Say _onlineSay(GameController g) {
  if (!g.onlineAvailable) return (line: 'Not available on this device', figure: '–', unit: '');
  if (!g.clubReady) return (line: 'My Club · Transfer Market', figure: 'Sign in', unit: 'with Google');
  final c = g.clubOrNull;
  if (c == null) return (line: g.clubBusy ? 'Loading your club…' : 'My Club · Transfer Market', figure: '–', unit: '');
  return (line: 'My Club · ${c.squad.length} players', figure: fmtMoney(g.wallet.balance), unit: 'club purse');
}

_Say _tourSay(GameController g) {
  if (!g.onlineAvailable) return (line: 'Not available on this device', figure: '–', unit: '');
  final t = g.tournament;
  if (!g.clubReady) return (line: '3 challenges a day', figure: '0/3', unit: 'won'); // signed out
  if (t == null) {
    return (line: g.tourBusy ? 'Loading today’s challenges…' : '3 challenges a day', figure: '–', unit: '');
  }
  final line = t.champion
      ? 'Champion today!'
      : (t.out ? 'New challenges at midnight' : (t.next == null ? '3 challenges a day' : 'Next: ${t.next!.team}'));
  return (line: line, figure: '${t.stage}/${t.challenges.length}', unit: 'won');
}

/// Home: Quick Play opens a sheet over this page, Daily Challenge and Play Online their own pages.
/// The ☰ menu has Profile, the theme, How to play and sign in / out.
class LobbyScreen extends StatefulWidget {
  final ThemeController themeCtl;
  const LobbyScreen({super.key, required this.themeCtl});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  /// The batter brought out by a double tap on the empty grass, with Home animations off.
  bool _egg = false;

  void _settingsChanged() => setState(() {});

  @override
  void dispose() {
    AppSettings.instance.removeListener(_settingsChanged);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    AppSettings.instance.addListener(_settingsChanged); // Home animations switched in Settings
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
    final p = context.pal;
    final light = p.bg.computeLuminance() >= .5;
    final scenes = AppSettings.instance.homeAnimations;
    final captain = scenes && AppSettings.instance.homeCaptain;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // status-bar icons that read on the grass: light on the dark ground, dark on the pale one
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: light ? _PitchPainter.farLight : _PitchPainter.farGreen,
        drawer: AppMenu(themeCtl: widget.themeCtl),
        body: Stack(
          fit: StackFit.expand,
          children: [
            // the ground stays put while the cards scroll over it
            RepaintBoundary(child: CustomPaint(painter: _PitchPainter(light: light, pitch: !captain))),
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
                        const SizedBox(height: 24),
                        _HomePlate(
                          icon: Icons.sports_cricket,
                          title: 'Quick Play',
                          say: (line: 'Pick an era · v the System', figure: '₹${fmtCr(teamBudget)} Cr', unit: 'purse'),
                          solid: p.batSolid,
                          on: Colors.white,
                          fill: p.batFill,
                          onTap: () => showQuickPlay(context),
                        ),
                        const SizedBox(height: 12),
                        _HomePlate(
                          icon: Icons.emoji_events,
                          title: 'Daily Challenge',
                          say: _tourSay(g),
                          solid: p.goldSolid,
                          on: p.goldInk,
                          fill: p.goldFill,
                          onTap: g.onlineAvailable ? () => _open(const TournamentScreen()) : null,
                        ),
                        const SizedBox(height: 12),
                        _HomePlate(
                          icon: Icons.public,
                          title: 'Play Online',
                          say: _onlineSay(g),
                          solid: p.bowlSolid,
                          on: Colors.white,
                          fill: p.bowlFill,
                          onTap: g.onlineAvailable ? () => _open(const OnlineLobbyScreen()) : null,
                        ),
                      ],
                    ),
                  ),
                )),
                // the captain and his field, or the batter, on the grass below the cards (never under them),
                // one launch each, when Settings → Home animations is on; off, the grass is empty and a double
                // tap brings out the batter (an easter egg). On a short screen the scene scrolls up with the cards.
                SliverFillRemaining(
                  hasScrollBody: false,
                  // at least 260 tall (a fixed height answers the sliver's size query without asking the
                  // scene, which lays out to whatever space it gets)
                  child: SizedBox(
                    height: 260,
                    child: captain
                        ? HomeCaptain(light: light, bottomInset: MediaQuery.paddingOf(context).bottom)
                        : (scenes || _egg)
                            ? HomeBatter(light: light, bottomInset: MediaQuery.paddingOf(context).bottom)
                            : GestureDetector(
                                key: const ValueKey('home-grass'),
                                behavior: HitTestBehavior.opaque,
                                onDoubleTap: () => setState(() => _egg = true),
                              ),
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

/// The top of the home page, on the grass: the menu button (stumps lying flat, like ☰) and the brand.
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
                  // a 34 px circle at the left of its 44 px tap area, so the title keeps clear of it
                  style: IconButton.styleFrom(alignment: Alignment.centerLeft, padding: EdgeInsets.zero),
                  onPressed: () => Scaffold.of(context).openDrawer(),
                  icon: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: light ? p.panel : ink.withValues(alpha: .18),
                      boxShadow: light ? const [BoxShadow(color: Color(0x2E10321E), blurRadius: 3, offset: Offset(0, 1))] : null,
                    ),
                    child: CustomPaint(painter: _StumpsMenuPainter(ink)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: const _BrandHeader(),
              ),
            ),
            const SizedBox(width: 44),
          ],
        ),
      ],
    );
  }
}

/// The home page's background, the whole screen: a mown outfield seen from behind the bowler's arm, the
/// stripes narrowing toward the far boundary, and, under the batter, the pitch down the middle (he draws the
/// creases; the captain's field has its own pitch).
/// In the light theme the stripes and the pitch start only below the cards, so the words stand on a plain page.
class _PitchPainter extends CustomPainter {
  /// The light theme's fresh green ground instead of the deep green one.
  final bool light;

  /// The batter's pitch down the middle; the captain's field draws its own.
  final bool pitch;
  const _PitchPainter({this.light = false, this.pitch = true});

  /// The far end of the light theme's ground.
  static const farLight = Color(0xFFE1F2DE);

  /// The far end of the ground, also the page colour behind it (overscroll, the drawer's edge).
  static const farGreen = Color(0xFF0B3D24);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;

    // the outfield: deep green, a little lighter toward the viewer; in the light theme the grass gets greener
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: light
              ? const [farLight, Color(0xFFCFE8CC), Color(0xFF98CF8C)]
              : const [farGreen, Color(0xFF14653A), Color(0xFF1B7A45)],
          stops: [0, light ? .58 : .55, 1],
        ).createShader(rect),
    );

    // mown stripes in perspective: each band is wide at the bottom and narrows toward a vanishing point
    // above the top edge
    const bands = 11;
    final vanish = Offset(w / 2, -h * .9);
    final stripe = Paint()..color = Colors.white.withValues(alpha: .06);
    // the light theme's stripes, pale and dark in turn, come up out of the page below the cards
    Paint fading(Color c) => Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.withValues(alpha: 0), c],
        stops: const [.61, .81],
      ).createShader(rect);
    final pale = fading(Colors.white.withValues(alpha: .2)), deep = fading(const Color(0xFF2E7D3F).withValues(alpha: .08));
    double xAt(double xBottom, double y) => vanish.dx + (xBottom - vanish.dx) * (y - vanish.dy) / (h - vanish.dy);
    final bw = w * 1.6 / bands;
    for (var i = 0; i < bands; i += light ? 1 : 2) {
      final x0 = -w * .3 + i * bw, x1 = x0 + bw;
      canvas.drawPath(
        Path()
          ..moveTo(x0, h)
          ..lineTo(x1, h)
          ..lineTo(xAt(x1, 0), 0)
          ..lineTo(xAt(x0, 0), 0)
          ..close(),
        light ? (i.isEven ? pale : deep) : stripe,
      );
    }

    // the pitch: a worn strip down the middle, fading out toward the far end
    final pw = math.min(w * .2, 110.0);
    final far = h * (light ? .61 : .12);
    final clay = light ? const Color(0xFFEEDFB6) : const Color(0xFFD8C08A);
    final strip = Path()
      ..moveTo(w / 2 - pw / 2, h)
      ..lineTo(w / 2 + pw / 2, h)
      ..lineTo(xAt(w / 2 + pw / 2, far), far)
      ..lineTo(xAt(w / 2 - pw / 2, far), far)
      ..close();
    if (pitch) {
      canvas.drawPath(
        strip,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [clay.withValues(alpha: 0), clay.withValues(alpha: light ? .96 : .28)],
          ).createShader(Rect.fromLTRB(0, far, w, h)),
      );
    }
    if (light) return;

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
          colors: [Colors.transparent, Colors.black.withValues(alpha: .42)],
          stops: const [.6, 1],
        ).createShader(sq),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PitchPainter old) => old.light != light || old.pitch != pitch;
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

/// The "Captain's Call" title, "Captain's" in light type and "Call" bold in gold (green on the light theme's grass), over
/// "T20 Strategy" (picked 2026-12-18). No logo: the player has just seen it on the launcher and the splash.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final light = p.bg.computeLuminance() >= .5;
    final call = light ? const Color(0xFF08834A) : bandGold;
    final ink = light ? p.text : Colors.white;
    final sub = light ? p.muted : Colors.white.withValues(alpha: .75);
    const title = TextStyle(fontSize: 32, letterSpacing: -.6, height: 1);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: 'Captain’s ', style: title.copyWith(fontWeight: FontWeight.w400, color: ink)),
              TextSpan(text: 'Call', style: title.copyWith(fontWeight: FontWeight.w800, color: call)),
            ]),
          ),
          const SizedBox(height: 6),
          Text('T20 Strategy', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: sub)),
        ],
      ),
    );
  }
}

/// A home-page card, built like the match screen's name plates: the icon on a tile in the card's colour ([solid], with
/// [on] for what is on it), a line over the title in capitals, a figure in a block tinted with [fill], and an arrow.
/// Greyed out when [onTap] is null.
class _HomePlate extends StatelessWidget {
  final IconData icon;
  final String title;
  final _Say say;
  final Color solid, on, fill;
  final VoidCallback? onTap;
  const _HomePlate(
      {required this.icon,
      required this.title,
      required this.say,
      required this.solid,
      required this.on,
      required this.fill,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final light = p.bg.computeLuminance() >= .5;
    const radius = BorderRadius.all(cardRadius);
    return Opacity(
      opacity: onTap == null ? .55 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: light
              ? const [
                  BoxShadow(color: Color(0x1A10321E), blurRadius: 2, offset: Offset(0, 1)),
                  BoxShadow(color: Color(0x1F10321E), blurRadius: 16, offset: Offset(0, 6)),
                ]
              : const [BoxShadow(color: Color(0x4D000000), blurRadius: 14, offset: Offset(0, 5))],
        ),
        child: Material(
          color: p.panel,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
              borderRadius: radius, side: BorderSide(color: light ? const Color(0x24103C22) : p.line)),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              enabled: onTap != null,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  height: 78 * largeText(context),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Ink(width: 52, color: solid, child: Icon(icon, size: 29, color: on)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            tvFit(Text(say.line, style: tvText(13, p.muted, w5, 1.2))),
                            const SizedBox(height: 1),
                            // the longest title just fits a narrow phone at the smaller size, so all three match
                            tvFit(tvLabel(
                                title, tvTitle(MediaQuery.sizeOf(context).width >= 400 ? 25 : 22.5, p.text, 27))),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Ink(
                        width: 74,
                        color: fill,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              tvFit(tvMoney(say.figure, p.text, 26), Alignment.center),
                              if (say.unit.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                tvFit(Text(say.unit, style: tvText(12, p.text, w5, 1.2)), Alignment.center),
                              ],
                            ],
                          ),
                        ),
                      ),
                      Ink(width: 26, color: solid, child: Icon(Icons.chevron_right_rounded, size: 24, color: on)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
