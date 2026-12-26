import 'package:flutter/material.dart';

import '../controller.dart';
import '../invite.dart';
import '../theme.dart';
import '../widgets.dart';
import 'how_to_play_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'tutorial_screen.dart';

/// The home page's ☰ menu: the account, Profile, the theme, Settings, the tutorial, How to play,
/// Invite friends, and sign in / out.
class AppMenu extends StatelessWidget {
  final ThemeController themeCtl;
  const AppMenu({super.key, required this.themeCtl});

  /// Closes the menu, then opens [page].
  static void _open(BuildContext context, Widget page) {
    final nav = Navigator.of(context);
    nav.pop();
    nav.push(MaterialPageRoute(builder: (_) => page));
  }

  static Future<void> _signIn(BuildContext context, GameController g) async {
    final messenger = ScaffoldMessenger.of(context);
    await g.clubSignIn();
    if (!g.clubReady && g.clubError.isNotEmpty) messenger.showSnackBar(SnackBar(content: Text(g.clubError)));
  }

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    final signedIn = g.clubReady;
    final name = g.clubApi.accountName, email = g.clubApi.accountEmail;
    final item = TextStyle(fontWeight: FontWeight.w700, color: p.text);
    return Drawer(
      backgroundColor: p.panel,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
              child: Row(
                children: [
                  AccountAvatar(name: signedIn ? (name ?? email) : null, size: 48),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(signedIn ? (name ?? 'Signed in') : 'Not signed in',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.text)),
                        Text(
                          signedIn ? (email ?? '') : 'Sign in to play online',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.line),
            const SizedBox(height: 6),
            ListTile(
              leading: Icon(Icons.person_outline, color: p.text),
              title: Text('Profile', style: item),
              onTap: () => _open(context, const ProfileScreen()),
            ),
            ListenableBuilder(
              listenable: themeCtl,
              builder: (context, _) => SwitchListTile(
                secondary: Icon(themeCtl.dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined, color: p.text),
                title: Text('Dark theme', style: item),
                value: themeCtl.dark,
                onChanged: (_) => themeCtl.toggle(),
              ),
            ),
            ListTile(
              leading: Icon(Icons.tune, color: p.text),
              title: Text('Settings', style: item),
              subtitle: Text('Sound, vibration and animations', style: TextStyle(fontSize: 12, color: p.muted)),
              onTap: () => _open(context, const SettingsScreen()),
            ),
            ListTile(
              leading: Icon(Icons.school_outlined, color: p.text),
              title: Text('Captain’s class', style: item),
              subtitle: Text('7 short lessons on players and plans', style: TextStyle(fontSize: 12, color: p.muted)),
              onTap: () {
                final nav = Navigator.of(context)..pop();
                openTutorial(nav.context); // the menu's own context goes as it closes
              },
            ),
            ListTile(
              leading: Icon(Icons.help_outline, color: p.text),
              title: Text('How to play', style: item),
              onTap: () => _open(context, const HowToPlayScreen()),
            ),
            Builder(
              builder: (context) => ListTile(
                leading: Icon(Icons.share_outlined, color: p.text),
                title: Text('Invite friends', style: item),
                subtitle: Text('Send a link to get the game', style: TextStyle(fontSize: 12, color: p.muted)),
                onTap: () => shareText(context, inviteText),
              ),
            ),
            const Spacer(),
            if (g.onlineAvailable) ...[
              Divider(height: 1, color: p.line),
              if (signedIn)
                ListTile(
                  leading: Icon(Icons.logout, color: p.red),
                  title: Text('Sign out', style: item.copyWith(color: p.red)),
                  onTap: () => askSignOut(context),
                )
              else
                ListTile(
                  leading: Icon(Icons.login, color: p.green),
                  title: Text(g.clubBusy ? 'Signing in…' : 'Sign in with Google', style: item),
                  onTap: g.clubBusy ? null : () => _signIn(context, g),
                ),
            ],
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
