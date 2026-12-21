import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'controller.dart';
import 'online_widgets.dart';
import 'theme.dart';
import 'widgets.dart';
import 'ball_loader.dart';

/// Coin-flip toss. Used for both "vs System" and online matches.
///
/// The winner is already decided by the controller (offline: random, online: server),
/// so the coin is simply animated to land on the matching face. The result is ALWAYS
/// shown, whoever wins:
///   * you win       -> choose bat / bowl
///   * System wins   -> shows what it chose, then Continue
///   * opponent wins -> shows "<opponent> is choosing…" until the server moves on
class TossScreen extends StatefulWidget {
  const TossScreen({super.key});
  @override
  State<TossScreen> createState() => _TossScreenState();
}

class _TossScreenState extends State<TossScreen> with SingleTickerProviderStateMixin {
  static const _flipMs = 2400;
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: _flipMs));
  bool _landed = false;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        HapticFeedback.lightImpact();
        setState(() => _landed = true);
      }
    });
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _started = true;
      _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final headsWon = g.tossHeadsWon;
    final headsTeam = g.tossHeadsIsMe ? g.myTeam : g.oppLabel;
    final tailsTeam = g.tossHeadsIsMe ? g.oppLabel : g.myTeam;
    final iWon = g.tossWinner == 0;

    return GroundScaffold(
      body: SafeArea(
        child: Narrow(
          max: 460,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              children: [
                OnlineBanner(g),
                const SizedBox(height: 8),
                Text('THE TOSS', style: TextStyle(fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w800, color: p.muted)),
                const SizedBox(height: 6),
                // as tall as the result from the start, so nothing below moves when the coin lands
                SizedBox(
                  height: MediaQuery.textScalerOf(context).scale(36),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        _landed ? (headsWon ? 'HEADS!' : 'TAILS!') : 'Captains are tossing…',
                        key: ValueKey(_landed),
                        style: TextStyle(
                          fontSize: _landed ? 30 : 15,
                          fontWeight: FontWeight.w900,
                          color: _landed ? p.orange : p.muted,
                          letterSpacing: _landed ? 1.5 : 0,
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 290,
                  child: AnimatedBuilder(
                    animation: _c,
                    builder: (context, _) => _Coin(t: _started ? _c.value : 0, headsResult: headsWon, landed: _landed),
                  ),
                ),
                // both cards take the taller one's height ("You" adds a line to one of them)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _FaceChip(face: 'HEADS', team: headsTeam, isYou: g.tossHeadsIsMe, decided: _landed, won: headsWon)),
                      const SizedBox(width: 10),
                      Expanded(child: _FaceChip(face: 'TAILS', team: tailsTeam, isYou: !g.tossHeadsIsMe, decided: _landed, won: !headsWon)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 350),
                    opacity: _landed ? 1 : 0,
                    child: IgnorePointer(
                      ignoring: !_landed,
                      child: _Result(g: g, iWon: iWon),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  final GameController g;
  final bool iWon;
  const _Result({required this.g, required this.iWon});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final String title = iWon ? 'You won the toss' : '${g.oppLabel} won the toss';
    Widget body;
    if (iWon) {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(g.isOnline && g.busy ? 'Sending your choice…' : 'Choose what to do first.', style: TextStyle(color: p.muted)),
          if (g.isOnline && g.turnLeft != null) ...[
            const SizedBox(height: 10),
            TurnTimer(g, what: 'bat or bowl — you bat first if time runs out'),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: PBtn('Bat first', g.busy ? null : () => g.chooseToss('bat'))),
              const SizedBox(width: 10),
              Expanded(child: PBtn('Bowl first', g.busy ? null : () => g.chooseToss('bowl'), secondary: true)),
            ],
          ),
        ],
      );
    } else if (!g.isOnline) {
      final choice = g.aiTossChoice ?? 'bat';
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${g.oppLabel} chose to $choice first.', style: TextStyle(color: p.muted)),
          const SizedBox(height: 14),
          SizedBox(width: double.infinity, child: PBtn('Continue', g.confirmAiToss)),
        ],
      );
    } else {
      body = Row(
        children: [
          const BallBounce(size: 16),
          const SizedBox(width: 10),
          Expanded(child: Text('${g.oppLabel} is choosing…', style: TextStyle(color: p.muted))),
        ],
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: Panel(
        padding: const EdgeInsets.all(18),
        borderColor: iWon ? p.green : p.line,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            body,
          ],
        ),
      ),
    );
  }
}

class _FaceChip extends StatelessWidget {
  final String face, team;
  final bool isYou, decided, won;
  const _FaceChip({required this.face, required this.team, required this.isYou, required this.decided, required this.won});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final hi = decided && won;
    // the winner stands out by colour only, so both cards stay the same size
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 300),
      opacity: decided && !won ? 0.5 : 1,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: hi ? Color.alphaBlend(p.green.withOpacity(.18), p.panel) : p.panel,
          border: Border.all(color: hi ? p.green : p.line, width: 1.5),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text('CAPTAIN’S $face',
                style: TextStyle(fontSize: 9.5, letterSpacing: .8, fontWeight: FontWeight.w800, color: p.muted)),
            const SizedBox(height: 3),
            Text(team, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            if (isYou) Text('You', style: TextStyle(fontSize: 10, color: p.green, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}

/// The flipping coin + ground shadow. [t] runs 0..1 over the flight.
class _Coin extends StatelessWidget {
  final double t;
  final bool headsResult, landed;
  const _Coin({required this.t, required this.headsResult, required this.landed});

  static const _size = 150.0;

  @override
  Widget build(BuildContext context) {
    // Spin quickly then settle: 7 full turns (+ half turn if it must land tails).
    final total = 2 * math.pi * 7 + (headsResult ? 0 : math.pi);
    final theta = total * Curves.easeOutCubic.transform(t);
    // Toss up and fall back down, with a tiny settle bounce at the end.
    final up = 4 * t * (1 - t); // 0 → 1 → 0
    final lift = 120 * up;
    final bounce = t > .92 ? math.sin((t - .92) / .08 * math.pi) * 6 : 0.0;
    final sway = math.sin(t * math.pi) * 10;
    final showHeads = math.cos(theta) >= 0;
    final shadowScale = 1 - .55 * up;

    return Stack(
      alignment: Alignment.bottomCenter,
      clipBehavior: Clip.none,
      children: [
        Positioned(
          bottom: 14,
          child: Container(
            width: _size * .85 * shadowScale,
            height: 16 * shadowScale,
            decoration: BoxDecoration(
              shape: BoxShape.rectangle,
              borderRadius: BorderRadius.circular(40),
              color: Colors.black.withOpacity(.38 * shadowScale),
              boxShadow: [BoxShadow(color: Colors.black.withOpacity(.25 * shadowScale), blurRadius: 14)],
            ),
          ),
        ),
        Positioned(
          bottom: 22 + lift + bounce,
          child: Transform.translate(
            offset: Offset(sway, 0),
            child: Transform.scale(
              scale: 1 + .25 * up,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0013)
                  ..rotateX(theta),
                child: showHeads
                    ? const _Face(heads: true, size: _size)
                    : Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.rotationX(math.pi), // un-mirror the back face
                        child: const _Face(heads: false, size: _size),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Face extends StatelessWidget {
  final bool heads;
  final double size;
  const _Face({required this.heads, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const RadialGradient(
          center: Alignment(-.35, -.4),
          radius: 1.0,
          colors: [Color(0xFFFFEFA8), Color(0xFFE9B93A), Color(0xFFB07C0C)],
          stops: [0, .55, 1],
        ),
        border: Border.all(color: const Color(0xFF8A5F06), width: 4),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.35), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Container(
        margin: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF8A5F06).withOpacity(.55), width: 2),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(heads ? '🏏' : '🏆', style: const TextStyle(fontSize: 48)),
            const SizedBox(height: 4),
            Text(
              heads ? 'HEADS' : 'TAILS',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, letterSpacing: 2, color: Color(0xFF6B4A06)),
            ),
          ],
        ),
      ),
    );
  }
}
