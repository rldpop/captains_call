import 'dart:async';

import 'package:flutter/material.dart';

import 'settings.dart';
import 'theme.dart';

/// Says that the server is taking its time, once [SlowLoad] calls for it.
const slowLoading = 'Slow connection, still trying…';

/// A soft grey bar where words or a figure from the server will be (picked 2026-12-25 over last-known values and a spinning
/// ball). It takes the height of a line of [style], so nothing moves when the words arrive. It breathes slowly, or stays
/// still with animations reduced. A screen reader hears "Loading" once a card: only from the bar with [says].
class LoadingBar extends StatefulWidget {
  final double width;
  final TextStyle style;
  final bool says;
  const LoadingBar(this.width, this.style, {super.key, this.says = false});

  @override
  State<LoadingBar> createState() => _LoadingBarState();
}

class _LoadingBarState extends State<LoadingBar> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800), value: 1);
  late final _fade = Tween(begin: .45, end: 1.0).animate(CurvedAnimation(parent: _c, curve: Curves.easeInOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (AppSettings.calm(context)) {
      _c.value = 1;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
    final size = MediaQuery.textScalerOf(context).scale(widget.style.fontSize ?? 14);
    return Semantics(
      label: widget.says ? 'Loading' : null,
      child: SizedBox(
        width: widget.width,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ExcludeSemantics(child: Text(' ', style: widget.style)), // the height of the line
            FadeTransition(
              opacity: _fade,
              child: Container(
                height: size * .72,
                decoration: BoxDecoration(
                    color: context.pal.muted.withValues(alpha: .24), borderRadius: BorderRadius.circular(4)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Tells [builder] once the wait has gone on for [after]. Show it only while something loads: each time it appears, the
/// wait starts again.
class SlowLoad extends StatefulWidget {
  static const after = Duration(seconds: 5);
  final Widget Function(BuildContext context, bool slow) builder;
  const SlowLoad({super.key, required this.builder});

  @override
  State<SlowLoad> createState() => _SlowLoadState();
}

class _SlowLoadState extends State<SlowLoad> {
  bool _slow = false;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(SlowLoad.after, () => setState(() => _slow = true));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _slow);
}
