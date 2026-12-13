import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../controller.dart';
import '../services/backend.dart';
import '../theme.dart';
import '../widgets.dart';
import '../ball_loader.dart';

/// The player's team name, which online opponents see: prefilled from the profile (or the Google name) and
/// saved on the server as a unique name. Shared by the Play Online and Profile pages.
class TeamName extends ChangeNotifier {
  final text = TextEditingController();
  bool loading = false, saving = false;

  /// The reserved name on the server ('' = none yet).
  String saved = '';

  /// The last save's result, and whether it worked.
  String? msg;
  bool msgOk = false;

  /// Why the profile could not be loaded, if it could not.
  String? loadError;

  TeamName() {
    text.addListener(_changed);
  }

  // The page may close while the server is answering: nothing may change after that.
  bool _disposed = false;
  void _changed() {
    if (!_disposed) notifyListeners();
  }

  static String tidy(String s) {
    final c = s.replaceAll(RegExp('[<>&"\'`\\\\§/]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return c.length > 24 ? c.substring(0, 24).trim() : c;
  }

  /// True when the text is a name the server already has: nothing to save.
  bool get isSaved => saved.isNotEmpty && tidy(text.text) == saved;

  /// Creates the profile on first use, then prefills the name.
  Future<void> load(GameController g) async {
    loading = true;
    loadError = null;
    _changed();
    String? err;
    try {
      final google = tidy(g.clubApi.accountName ?? '');
      await Backend.registerUser(google.length < 3 ? 'Captain' : google);
      final pr = await Backend.loadProfile();
      if (_disposed) return;
      saved = (pr != null && pr.reserved) ? pr.name : '';
      text.text = saved.isNotEmpty ? saved : (google.isNotEmpty ? google : (pr?.name ?? ''));
      g.myName = saved;
    } on FirebaseFunctionsException catch (e) {
      err = e.message ?? e.code;
    } catch (e) {
      err = '$e';
    }
    loadError = err;
    loading = false;
    _changed();
  }

  /// Saves the name on the server (unique across players). Returns true on success.
  Future<bool> save(GameController g) async {
    final n = tidy(text.text);
    if (n.length < 3) {
      msg = 'Team name must be 3-24 characters.';
      msgOk = false;
      _changed();
      return false;
    }
    saving = true;
    msg = null;
    _changed();
    var ok = false;
    try {
      final stored = await Backend.setTeamName(n);
      g.myName = stored; // saved on the server, even if this page has closed meanwhile
      if (_disposed) return true;
      saved = stored;
      text.text = stored;
      msg = 'Team name saved';
      msgOk = ok = true;
    } on FirebaseFunctionsException catch (e) {
      msg = e.code == 'already-exists' ? 'That team name is taken. Please try another.' : (e.message ?? e.code);
      msgOk = false;
    } catch (e) {
      msg = '$e';
      msgOk = false;
    }
    saving = false;
    _changed();
    return ok;
  }

  /// Saves the name if it differs from the server's. Returns false if it could not be saved.
  Future<bool> ensureSaved(GameController g) async => tidy(text.text) == saved || await save(g);

  @override
  void dispose() {
    _disposed = true;
    text.dispose();
    super.dispose();
  }
}

/// The team name box with its Save button and the last save's result.
class TeamNameField extends StatelessWidget {
  final TeamName name;
  final bool enabled;
  const TeamNameField(this.name, {super.key, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    final g = GameScope.of(context);
    final p = context.pal;
    return ListenableBuilder(
      listenable: name,
      builder: (context, _) {
        if (name.loading) {
          return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Center(child: BallSpinner(size: 28)));
        }
        final border = OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: p.line));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: name.text,
                    enabled: enabled && !name.saving,
                    maxLength: 24,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => name.save(g),
                    style: TextStyle(color: p.text),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'Team name',
                      hintStyle: TextStyle(color: p.muted),
                      filled: true,
                      fillColor: p.field,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      enabledBorder: border,
                      disabledBorder: border,
                      focusedBorder: border.copyWith(borderSide: BorderSide(color: p.green)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PBtn(
                  name.saving ? 'Saving…' : (name.isSaved ? 'Saved ✓' : 'Save'),
                  !enabled || name.saving || name.isSaved ? null : () => name.save(g),
                  secondary: true,
                ),
              ],
            ),
            if (name.msg != null || name.loadError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(name.msg ?? name.loadError!,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: name.msg != null && name.msgOk ? p.green : p.red)),
              ),
          ],
        );
      },
    );
  }
}
