import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../main.dart';
import '../session.dart';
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
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign in on the computer?'),
        content: Text('It will open as ${widget.session.username}.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign in'),
          ),
        ],
      ),
    );
    if (agreed != true) return;
    try {
      await widget.session.api.approveLogin(code);
      _say('Connected. Look at the computer.');
    } on ApiException catch (error) {
      if (error.status == 401) await widget.session.expire();
      _say(error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('AirMuse', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            onPressed: widget.session.signOut,
            tooltip: 'Sign out',
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: switch (_tab) {
        0 => _Welcome(username: widget.session.username ?? '', onScan: _scan),
        1 => RankingTab(session: widget.session),
        _ => ScoresTab(session: widget.session),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Play'),
          NavigationDestination(icon: Icon(Icons.leaderboard), label: 'Ranking'),
          NavigationDestination(icon: Icon(Icons.history), label: 'My scores'),
        ],
      ),
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.username, required this.onScan});

  final String username;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Hi, $username',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 32),
          Material(
            color: amber,
            borderRadius: BorderRadius.circular(32),
            child: InkWell(
              onTap: onScan,
              borderRadius: BorderRadius.circular(32),
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 56),
                child: Column(
                  children: [
                    Icon(Icons.qr_code_scanner, size: 96, color: ink),
                    SizedBox(height: 16),
                    Text(
                      'Scan to play',
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
