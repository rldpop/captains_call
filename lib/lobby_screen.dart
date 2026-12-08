import 'package:flutter/material.dart';
import 'controller.dart';
import 'models.dart';
import 'stadiums.dart';
import 'theme.dart';
import 'screens/online_lobby_screen.dart';
import 'club.dart';
import 'transfer_screen.dart';
import 'widgets.dart';

void _openTransfers(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TransferScreen()));

class LobbyScreen extends StatelessWidget {
  final ThemeController themeCtl;
  const LobbyScreen({super.key, required this.themeCtl});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return Scaffold(
      body: SafeArea(
        child: Narrow(
          max: 720,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Row(
                children: [
                  const SizedBox(width: 44),
                  const Expanded(child: _BrandHeader()),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      tooltip: 'Toggle theme',
                      style: IconButton.styleFrom(
                        backgroundColor: p.panel2,
                        side: BorderSide(color: p.line),
                      ),
                      onPressed: themeCtl.toggle,
                      icon: Text(themeCtl.dark ? '🌙' : '☀️', style: const TextStyle(fontSize: 20)),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 18),
                child: Text(
                  'Build an XI on a ₹100 Cr purse and outthink the system',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted),
                ),
              ),
              const SmallLabel('Overs per innings'),
              const SizedBox(height: 4),
              OversPicker(g),
              const SizedBox(height: 12),
              const SmallLabel('Era (Play vs System)'),
              const SizedBox(height: 4),
              _Eras(g),
              const SizedBox(height: 12),
              const SmallLabel('Stadium'),
              const SizedBox(height: 4),
              StadiumPicker(
                key: ValueKey('era-${g.eraIdx}'),
                venues: g.world.venues,
                leaguePar: g.world.leaguePar,
                selected: g.groundIdx,
                onSelect: g.setGround,
              ),
              const SizedBox(height: 18),
              _MenuCard(icon: '🖥️', title: 'Play vs System', onTap: g.startVsSystem),
              if (g.onlineAvailable) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _MenuCard(
                        icon: '💱',
                        title: 'Transfer Market',
                        subtitle: g.clubOrNull == null
                            ? 'Buy · sell · swap'
                            : 'Buy · sell · swap · ${fmtMoney(g.wallet.balance)}',
                        height: 130,
                        onTap: () => _openTransfers(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _MenuCard(
                        icon: '🛡️',
                        title: 'Play with My Club',
                        subtitle:
                            g.clubOrNull == null ? 'Open your club first' : '${g.club.squad.length} players · no purse',
                        height: 130,
                        // The squad comes from the server: open the market (sign-in / load) if it isn't here yet.
                        onTap: () => g.clubOrNull == null ? _openTransfers(context) : g.startVsSystem(withClub: true),
                      ),
                    ),
                  ],
                ),
              ],
              if (g.onlineAvailable) ...[
                const SizedBox(height: 14),
                _MenuCard(
                  icon: '🌐',
                  title: 'Play Online',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnlineLobbyScreen())),
                ),
              ],
              const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }
}

/// App logo + "CAPTAIN'S CALL" wordmark with a gold "CALL", matching the launcher icon.
class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final dark = p.bg.computeLuminance() < .5;
    final gold = dark ? const Color(0xFFFBBF24) : const Color(0xFFB27C00);
    const title = TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: .8, height: 1);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child:
                Image.asset('assets/icon/app_icon_256.png', width: 52, height: 52, filterQuality: FilterQuality.medium),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'CAPTAIN’S ', style: title.copyWith(color: p.text)),
                  TextSpan(text: 'CALL', style: title.copyWith(color: gold)),
                ]),
              ),
              const SizedBox(height: 5),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 18, height: 2, color: gold),
                  const SizedBox(width: 6),
                  Text(
                    'T20 STRATEGY',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 3, color: p.muted),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MenuCard extends StatelessWidget {
  final String icon, title;
  final String? subtitle;
  final double height;
  final VoidCallback onTap;
  const _MenuCard({required this.icon, required this.title, required this.onTap, this.subtitle, this.height = 170});
  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.green),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [p.green.withOpacity(.20), p.panel],
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(icon, style: TextStyle(fontSize: height < 150 ? 34 : 46)),
              SizedBox(height: height < 150 ? 6 : 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(title, style: TextStyle(fontSize: height < 150 ? 16 : 19, fontWeight: FontWeight.w800)),
                ),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(subtitle!, style: TextStyle(fontSize: 11.5, color: p.muted, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Era cards for Play vs System; the selected era's player and venue data is used.
/// Match length: 20 or 5 overs per innings, as two cards. Shared by the home and online pages,
/// so both show the same choice. [enabled] false greys it out (e.g. while searching online).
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

class _Eras extends StatelessWidget {
  final GameController g;
  const _Eras(this.g);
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
