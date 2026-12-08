import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../services/backend.dart';

class BackendTestScreen extends StatefulWidget {
  const BackendTestScreen({super.key});

  @override
  State<BackendTestScreen> createState() => _BackendTestScreenState();
}

class _BackendTestScreenState extends State<BackendTestScreen> {
  final _name = TextEditingController(text: 'Captain');
  bool _busy = false;
  String? _msg;
  MySquad? _squad;

  @override
  void initState() {
    super.initState();
    if (Backend.signedIn) _run(_load);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _squad = await Backend.loadSquad();
  }

  Future<void> _run(Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _msg = null;
    });
    try {
      await job();
    } on FirebaseFunctionsException catch (e) {
      _msg = '${e.code}: ${e.message}';
    } on FirebaseException catch (e) {
      _msg = '${e.code}: ${e.message}';
    } catch (e) {
      _msg = '$e';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _signIn() => _run(() async {
        await Backend.signInAnonymously();
        await _load();
        _msg = 'Signed in. ${_squad == null ? "Not registered yet." : "Profile found."}';
      });

  Future<void> _register() => _run(() async {
        final created = await Backend.registerUser(_name.text);
        await _load();
        _msg = created ? 'Registered! Starter squad issued.' : 'Already registered.';
      });

  Future<void> _signOut() => _run(() async {
        await Backend.signOut();
        _squad = null;
        _msg = 'Signed out.';
      });

  Color _roleColor(String role) {
    switch (role) {
      case 'wk':
        return Colors.purple;
      case 'bowl':
        return Colors.red;
      case 'all':
        return Colors.orange;
      default:
        return Colors.blue;
    }
  }

  Widget _tile(PlayerCard p, {bool captain = false}) {
    return ListTile(
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: _roleColor(p.role),
        child: Text(p.role.toUpperCase(), style: const TextStyle(fontSize: 9, color: Colors.white)),
      ),
      title: Text('${p.name}${captain ? "  (C)" : ""}'),
      subtitle: Text('bat ${p.bat} • bowl ${p.bowl} • ${p.rarity}'),
      trailing: Text('${p.price} cr', style: const TextStyle(fontWeight: FontWeight.bold)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final squad = _squad;
    final signedIn = Backend.signedIn;
    final xiCost = squad == null ? 0.0 : squad.xi.fold<double>(0, (s, p) => s + p.price);

    return Scaffold(
      appBar: AppBar(title: const Text("Captain's Call · backend test")),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(signedIn ? 'UID: ${Backend.uid}' : 'Not signed in', style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 12),
          if (!signedIn)
            FilledButton(onPressed: _busy ? null : _signIn, child: const Text('1. Sign in (anonymous)')),
          if (signedIn && squad == null) ...[
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Display name (3-24 chars)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            FilledButton(onPressed: _busy ? null : _register, child: const Text('2. Register & get starter squad')),
          ],
          if (signedIn)
            Row(children: [
              TextButton(onPressed: _busy ? null : () => _run(_load), child: const Text('Refresh')),
              TextButton(onPressed: _busy ? null : _signOut, child: const Text('Sign out')),
            ]),
          if (_busy) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: SelectableText(_msg!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
            ),
          if (squad != null) ...[
            const Divider(),
            Text('${squad.displayName} · ${squad.points} points', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            const Text('Online play now lives in the main app (lib/main.dart → Play Online).',
                style: TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            Text('Playing XI (${squad.xi.length}) · ${xiCost.toStringAsFixed(1)} cr',
                style: Theme.of(context).textTheme.titleSmall),
            ...squad.xi.map((p) => _tile(p, captain: p.id == squad.captainId)),
            const SizedBox(height: 8),
            Text('Bench (${squad.bench.length})', style: Theme.of(context).textTheme.titleSmall),
            ...squad.bench.map(_tile),
          ],
        ],
      ),
    );
  }
}
