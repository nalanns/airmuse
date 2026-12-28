import 'package:material_ui/material_ui.dart';

import '../main.dart';
import '../session.dart';
import 'scan_screen.dart';

class ConnectScreen extends StatelessWidget {
  const ConnectScreen({super.key, required this.session});

  final Session session;

  Future<void> _scan(BuildContext context) async {
    final link = await scanQr(context);
    if (link != null) await session.connect(link);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'AirMuse',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 56, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              const Text(
                'Open AirMuse on a computer and scan the QR code on its screen.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 18, color: muted),
              ),
              const SizedBox(height: 40),
              FilledButton.icon(
                onPressed: () => _scan(context),
                icon: const Icon(Icons.qr_code_scanner),
                label: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Text('Scan', style: TextStyle(fontSize: 20)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
