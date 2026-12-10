import 'package:flutter/material.dart';

import '../club.dart';
import '../controller.dart';
import '../services/backend.dart';
import '../theme.dart';
import '../widgets.dart';
import 'team_name.dart';

/// Asks, then signs out of Google. Returns true once signed out. Used by the menu and the Profile page.
Future<bool> askSignOut(BuildContext context) async {
  final g = GameScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final who = g.clubApi.accountEmail ?? g.clubApi.accountName;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Sign out?'),
      content: Text('${who == null ? 'You' : 'Sign out of $who? You'} can sign in again any time: '
          'your club stays with your Google account.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sign out')),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    await g.signOut();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not sign out: $e')));
    return false;
  }
  messenger.showSnackBar(const SnackBar(content: Text('Signed out')));
  return true;
}

/// Asks twice, then deletes the account and its club for good. Returns true once deleted.
Future<bool> askDeleteAccount(BuildContext context) async {
  final g = GameScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete account?'),
      content: const Text('This permanently deletes your club squad, balance, team name and tournament '
          'progress, and removes your sign-in from Captain’s Call. It cannot be undone. '
          'Play vs System keeps working without an account.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Delete for good'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    await g.deleteAccount();
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not delete the account: $e')));
    return false;
  }
  messenger.showSnackBar(const SnackBar(content: Text('Your account has been deleted')));
  return true;
}

/// A round badge with the account's first letter (a person icon when there is no name).
class AccountAvatar extends StatelessWidget {
  final String? name;
  final double size;
  const AccountAvatar({super.key, this.name, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    final t = (name ?? '').trim();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: p.green.withValues(alpha: .18),
      child: t.isEmpty
          ? Icon(Icons.person, size: size * .55, color: p.green)
          : Text(t.characters.first.toUpperCase(),
              style: TextStyle(fontSize: size * .42, fontWeight: FontWeight.w800, color: p.green)),
    );
  }
}

/// Profile, from the ☰ menu: the Google account, the team name online opponents see, the club's squad,
/// balance and today's limits, and sign in / out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TeamName();
  int? _today; // online matches started today, null until loaded
  bool _signingIn = false;
  String? _error;

  GameController get _g => GameScope.of(context);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _g.clubReady) _loadAccount();
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  /// The club (fresh: online matches may have paid rewards), the team name and today's online matches.
  Future<void> _loadAccount() async {
    final g = _g;
    if (!g.clubBusy) g.loadClub();
    await _name.load(g);
    try {
      final n = await Backend.onlineMatchesToday();
      if (mounted) setState(() => _today = n);
    } catch (_) {}
  }

  Future<void> _signIn() async {
    final g = _g;
    setState(() {
      _signingIn = true;
      _error = null;
    });
    await g.clubSignIn();
    if (!mounted) return;
    setState(() {
      _signingIn = false;
      if (!g.clubReady && g.clubError.isNotEmpty) _error = g.clubError;
    });
    if (g.clubReady) await _loadAccount();
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return GroundScaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        child: Narrow(
          max: 460,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: g.clubReady ? _signedIn(g, p) : _signedOut(g, p),
          ),
        ),
      ),
    );
  }

  List<Widget> _signedOut(GameController g, Pal p) => [
        const SizedBox(height: 24),
        const Center(child: AccountAvatar(size: 72)),
        const SizedBox(height: 12),
        const Text('Not signed in',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          g.onlineAvailable
              ? 'Sign in with Google to keep a club, buy and sell players and play online. '
                  'Play vs System works without signing in.'
              : 'Sign-in is not available on this device. Play vs System works without it.',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.muted),
        ),
        if (g.onlineAvailable) ...[
          const SizedBox(height: 18),
          PBtn(_signingIn ? 'Signing in…' : 'Sign in with Google', _signingIn ? null : _signIn),
        ],
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SelectableText(_error!, textAlign: TextAlign.center, style: TextStyle(color: p.red)),
          ),
      ];

  List<Widget> _signedIn(GameController g, Pal p) {
    final name = g.clubApi.accountName, email = g.clubApi.accountEmail;
    final c = g.clubOrNull;
    final w = g.todayWallet;
    return [
      Panel(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            AccountAvatar(name: name ?? email, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name ?? 'Signed in',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  if (email != null)
                    Text(email,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      const SmallLabel('Team name'),
      const SizedBox(height: 4),
      TeamNameField(_name),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text('Online opponents see this name. No one else can use it.',
            style: TextStyle(fontSize: 11.5, color: p.muted)),
      ),
      const SizedBox(height: 16),
      const SmallLabel('My Club'),
      const SizedBox(height: 4),
      Panel(
        child: c == null
            ? Text(g.clubBusy ? 'Loading your club…' : (g.clubError.isNotEmpty ? g.clubError : 'Your club has not loaded.'),
                style: TextStyle(color: !g.clubBusy && g.clubError.isNotEmpty ? p.red : p.muted))
            : Column(
                children: [
                  _Stat('Players', '${c.squad.length}'),
                  _Stat('Balance', fmtMoney(g.wallet.balance)),
                  _Stat('Buys today', '${w.buys}/$maxBuysPerDay'),
                  _Stat('Sells today', '${w.sells}/$maxSellsPerDay'),
                  _Stat('Exchanges today', '${w.exchanges}/$maxExchangesPerDay'),
                  if (_today != null) _Stat('Online matches today', '$_today/${Backend.maxOnlineMatchesPerDay}'),
                ],
              ),
      ),
      const SizedBox(height: 22),
      PBtn('Sign out', () => askSignOut(context), secondary: true),
      const SizedBox(height: 10),
      Center(
        child: TextButton(
          onPressed: () => askDeleteAccount(context),
          child: Text('Delete account', style: TextStyle(color: p.red)),
        ),
      ),
    ];
  }
}

/// One label / value line in the My Club panel.
class _Stat extends StatelessWidget {
  final String label, value;
  const _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    final p = context.pal;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: TextStyle(color: p.muted))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
