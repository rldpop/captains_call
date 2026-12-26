import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'club.dart';
import 'controller.dart';
import 'engine.dart' show teamBudget;
import 'home_batter.dart';
import 'home_captain.dart';
import 'home_ground.dart';
import 'loading_bars.dart';
import 'settings.dart';
import 'theme.dart';
import 'tv_style.dart';
import 'screens/app_menu.dart';
import 'screens/online_lobby_screen.dart';
import 'screens/tournament_screen.dart';
import 'screens/tutorial_screen.dart';
import 'screens/vs_system_screen.dart';
import 'widgets.dart';

/// What a home card says: a line under its title, and a figure with its unit at the end. While the server's answer is on
/// its way there are grey bars in their place; if it didn't come, a tap on the card asks again.
class _Say {
  final String line, figure, unit;
  final bool loading;
  final VoidCallback? retry;
  const _Say(this.line, this.figure, [this.unit = '', this.retry]) : loading = false;
  const _Say.loading()
      : line = '',
        figure = '',
        unit = '',
        loading = true,
        retry = null;
  const _Say.failed(VoidCallback retry) : this('Couldn’t load · tap to retry', '', '', retry);
}

_Say _onlineSay(GameController g) {
  if (!g.onlineAvailable) return const _Say('Not available on this device', '–');
  if (!g.clubReady) return const _Say('My Club · Transfer Market', 'Sign in', 'with Google');
  final c = g.clubOrNull;
  if (c == null) {
    if (g.clubBusy) return const _Say.loading();
    return g.clubError.isEmpty ? const _Say('My Club · Transfer Market', '–') : _Say.failed(g.loadClub);
  }
  return _Say('My Club · ${c.squad.length} players', fmtMoney(g.wallet.balance), 'club purse');
}

_Say _tourSay(GameController g) {
  if (!g.onlineAvailable) return const _Say('Not available on this device', '–');
  final t = g.tournament;
  if (!g.clubReady) return const _Say('3 challenges a day', '0/3', 'won'); // signed out
  if (t == null) {
    // after a sign-in the club comes first, then the challenges
    if (g.tourBusy || (g.clubBusy && g.clubOrNull == null && g.tourError.isEmpty)) return const _Say.loading();
    return g.tourError.isEmpty ? const _Say('3 challenges a day', '–') : _Say.failed(g.loadTournament);
  }
  final line = t.champion
      ? 'Champion today!'
      : (t.out ? 'New challenges at midnight' : (t.next == null ? '3 challenges a day' : 'Next: ${t.next!.team}'));
  return _Say(line, '${t.stage}/${t.challenges.length}', 'won');
}

/// Home: Quick Play opens a sheet over this page, Daily Challenge and Play Online their own pages.
/// The ☰ menu has Profile, the theme, the tutorial, How to play and sign in / out.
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
      if (AppSettings.instance.takeTutorial()) openTutorial(context); // the first launch
    });
  }

  void _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final light = context.pal.bg.computeLuminance() >= .5, look = HomeLook.of(light);
    final scenes = AppSettings.instance.homeAnimations;
    final captain = scenes && AppSettings.instance.homeCaptain;
    final who = captain ? LawnFor.captain : (scenes || _egg ? LawnFor.batter : LawnFor.nobody);
    final foot = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // status-bar icons that read on the page: light on the dark one, dark on the pale one
      value: light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: look.page.first,
        drawer: AppMenu(themeCtl: widget.themeCtl),
        body: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: CustomPaint(painter: HomePagePainter(look))),
            CustomScrollView(
              physics: const ClampingScrollPhysics(), // no bounce, which would lift the lawn off the foot of the screen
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
                          say: _Say('Pick an era · v the System', '₹${fmtCr(teamBudget)} Cr', 'purse'),
                          look: look,
                          tile: look.quick,
                          onTap: () => showQuickPlay(context),
                        ),
                        const SizedBox(height: 12),
                        _HomePlate(
                          icon: Icons.emoji_events,
                          title: 'Daily Challenge',
                          say: _tourSay(g),
                          look: look,
                          tile: look.daily,
                          onTap: g.onlineAvailable ? () => _open(const TournamentScreen()) : null,
                        ),
                        const SizedBox(height: 12),
                        _HomePlate(
                          icon: Icons.public,
                          title: 'Play Online',
                          say: _onlineSay(g),
                          look: look,
                          tile: look.online,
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
                    child: CustomPaint(
                      painter: LawnPainter(look, who, bottomInset: foot),
                      child: switch (who) {
                        LawnFor.captain => HomeCaptain(light: light, bottomInset: foot),
                        LawnFor.batter => HomeBatter(light: light, bottomInset: foot),
                        LawnFor.nobody => GestureDetector(
                            key: const ValueKey('home-grass'),
                            behavior: HitTestBehavior.opaque,
                            onDoubleTap: () => setState(() => _egg = true),
                          ),
                      },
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
    final ink = light ? p.text : Colors.white, look = HomeLook.of(light);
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
                      color: look.menu,
                      border: Border.all(color: look.menuLine),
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

/// The "Captain's Call" title, "Captain's" in light type and "Call" bold in gold (green in the light theme), over
/// "T20 Strategy" (picked 2026-12-18). No logo: the player has just seen it on the launcher and the splash.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final light = p.bg.computeLuminance() >= .5;
    final call = light ? const Color(0xFF08834A) : bandGold;
    final ink = light ? p.text : Colors.white;
    final sub = HomeLook.of(light).soft;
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

/// A home-page card, a plain one like the inner pages' (picked 2026-12-22): the icon on a soft tile, the only colour, then the
/// title over its line, the figure over its unit and an arrow. [tile] is the tile's colour and the icon's. Greyed out when
/// [onTap] is null.
class _HomePlate extends StatelessWidget {
  final IconData icon;
  final String title;
  final _Say say;
  final HomeLook look;
  final (Color, Color) tile;
  final VoidCallback? onTap;
  const _HomePlate(
      {required this.icon,
      required this.title,
      required this.say,
      required this.look,
      required this.tile,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ink = context.pal.text, screen = MediaQuery.sizeOf(context), wide = screen.width >= 400;
    const radius = BorderRadius.all(cardRadius);
    final small = tvText(13, look.soft, w5, 1.2), unit = tvText(12.5, look.soft, w5, 1.2);
    final figure = tvFigure(wide ? 24 : 22, ink, (wide ? 24 : 22) * .98);
    return Opacity(
      opacity: onTap == null ? .55 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: radius, boxShadow: look.shadow),
        child: Material(
          color: look.card,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: look.line)),
          child: MergeSemantics(
            child: Semantics(
              button: true,
              enabled: onTap != null,
              child: InkWell(
                onTap: onTap == null ? null : say.retry ?? onTap,
                child: SizedBox(
                  // a little taller on a tall phone; on a short one the lawn needs the room
                  height: (screen.height * .108).clamp(78.0, 92.0) * largeText(context),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Ink(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(color: tile.$1, borderRadius: radius),
                        child: Icon(icon, size: 26, color: tile.$2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            tvFit(tvLabel(title, tvTitle(wide ? 26 : 23.5, ink, 27))),
                            const SizedBox(height: 2),
                            if (say.loading)
                              SlowLoad(
                                  builder: (_, slow) => tvFit(
                                      slow ? Text(slowLoading, style: small) : LoadingBar(140, small, says: true)))
                            else
                              tvFit(Text(say.line, style: small)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      ConstrainedBox(
                        // with large text the figure shrinks, not the words beside it
                        constraints: BoxConstraints(maxWidth: wide ? 88 : 76),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (say.loading) ...[
                              LoadingBar(56, figure),
                              const SizedBox(height: 3),
                              LoadingBar(40, unit),
                            ] else if (say.retry != null)
                              Icon(Icons.refresh_rounded, size: 24, color: look.soft)
                            else
                              tvFit(tvMoney(say.figure, ink, wide ? 24 : 22), Alignment.centerRight),
                            if (say.unit.isNotEmpty) ...[
                              const SizedBox(height: 3),
                              tvFit(Text(say.unit, style: unit), Alignment.centerRight),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(Icons.chevron_right_rounded, size: 22, color: look.arrow),
                      const SizedBox(width: 6),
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
