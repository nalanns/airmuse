import 'package:material_ui/material_ui.dart';

import '../session.dart';
import '../theme.dart';
import '../widgets/note_stream.dart';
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Expanded(
              child: Padding(padding: EdgeInsets.only(top: 24, bottom: 32), child: NoteStream()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('AirMuse', style: heading(60, weight: FontWeight.w700)),
                  const SizedBox(height: 14),
                  const Text(
                    'Play songs in the air. Sing them. Beat your friends.',
                    style: TextStyle(fontSize: 20, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Open AirMuse on a computer and scan the code on its screen.',
                    style: TextStyle(fontSize: 16, height: 1.4, color: muted),
                  ),
                  const SizedBox(height: 28),
                  FilledButton.icon(
                    onPressed: () => _scan(context),
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('Scan'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
