import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../session.dart';
import '../theme.dart';
import 'play_tab.dart';
import 'ranking_tab.dart';
import 'scan_screen.dart';
import 'scores_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.session});

  final Session session;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _approvePending());
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _scan() async {
    final link = await scanQr(context);
    if (link == null) return;
    await widget.session.connect(link);
    await _approvePending();
  }

  Future<void> _approvePending() async {
    if (!mounted || !widget.session.signedIn) return;
    final code = widget.session.takePendingLogin();
    if (code == null) return;
    final agreed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ApproveSheet(username: widget.session.username ?? ''),
    );
    if (agreed != true) return;
    try {
      await widget.session.api.approveLogin(code);
      unawaited(HapticFeedback.mediumImpact());
      _say('Connected. Look at the computer.');
    } on ApiException catch (error) {
      if (error.status == 401) await widget.session.expire();
      _say(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: switch (_tab) {
          0 => PlayTab(session: widget.session, onScan: _scan),
          1 => RankingTab(session: widget.session),
          _ => ScoresTab(session: widget.session),
        },
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.music_note), label: 'Play'),
          NavigationDestination(icon: Icon(Icons.leaderboard), label: 'Ranking'),
          NavigationDestination(icon: Icon(Icons.history), label: 'My scores'),
        ],
      ),
    );
  }
}

class _ApproveSheet extends StatelessWidget {
  const _ApproveSheet({required this.username});

  final String username;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.laptop_mac, size: 56, color: amber),
            const SizedBox(height: 18),
            Text('Sign in on the computer?', textAlign: TextAlign.center, style: heading(26)),
            const SizedBox(height: 10),
            Text(
              'It will open as $username.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, color: muted),
            ),
            const SizedBox(height: 28),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Sign in'),
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
