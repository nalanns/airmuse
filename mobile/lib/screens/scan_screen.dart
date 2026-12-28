import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../main.dart';
import '../qr.dart';

Future<QrLink?> scanQr(BuildContext context) =>
    Navigator.of(context)
        .push<QrLink>(MaterialPageRoute<QrLink>(builder: (context) => const ScanScreen()));

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  bool _done = false;
  String _hint = 'Point the camera at the QR code on the computer.';

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final link = QrLink.parse(barcode.rawValue);
      if (link == null) {
        setState(() => _hint = 'This is not an AirMuse code.');
      } else if (link.loginCode == null) {
        setState(() => _hint = 'This is a live room. Open it with the Camera app.');
      } else {
        _done = true;
        Navigator.of(context).pop(link);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Scan')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'The camera could not start. Allow the camera for AirMuse in Settings.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                border: Border.all(color: amber, width: 5),
                borderRadius: BorderRadius.circular(32),
              ),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              color: ink,
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 44),
              child: Text(_hint, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}
