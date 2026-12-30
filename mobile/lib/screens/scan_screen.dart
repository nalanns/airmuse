import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../qr.dart';
import '../theme.dart';

Future<QrLink?> scanQr(BuildContext context) => Navigator.of(context).push<QrLink>(
  MaterialPageRoute<QrLink>(fullscreenDialog: true, builder: (context) => const ScanScreen()),
);

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with SingleTickerProviderStateMixin {
  late final _sweep = AnimationController(vsync: this, duration: const Duration(seconds: 2));
  bool _done = false;
  String _hint = 'Point the camera at the code on the computer.';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _sweep.stop();
    } else if (!_sweep.isAnimating) {
      _sweep.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _sweep.dispose();
    super.dispose();
  }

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
        HapticFeedback.mediumImpact();
        Navigator.of(context).pop(link);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => const Center(
              child: Padding(
                padding: EdgeInsets.all(48),
                child: Text(
                  'The camera could not start. Allow the camera for AirMuse in Settings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17),
                ),
              ),
            ),
          ),
          IgnorePointer(child: CustomPaint(painter: _FramePainter(_sweep))),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: IconButton.filled(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                      style: IconButton.styleFrom(backgroundColor: card, foregroundColor: light),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                  const Spacer(),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(22)),
                    child: Text(
                      _hint,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.sweep) : super(repaint: sweep);

  final Animation<double> sweep;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Rect.fromCenter(
      center: size.center(const Offset(0, -20)),
      width: 264,
      height: 264,
    );
    final hole = RRect.fromRectAndRadius(frame, const Radius.circular(32));
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        Path()..addRRect(hole),
      ),
      Paint()..color = ink.withValues(alpha: 0.72),
    );

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = amber;
    final corner = Path()
      ..moveTo(-132, -72)
      ..lineTo(-132, -100)
      ..arcToPoint(const Offset(-100, -132), radius: const Radius.circular(32))
      ..lineTo(-72, -132);
    for (final (x, y) in const [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
      canvas
        ..save()
        ..translate(frame.center.dx, frame.center.dy)
        ..scale(x, y)
        ..drawPath(corner, stroke)
        ..restore();
    }

    final y = frame.top + 28 + (frame.height - 56) * Curves.easeInOut.transform(sweep.value);
    canvas.drawLine(
      Offset(frame.left + 28, y),
      Offset(frame.right - 28, y),
      stroke
        ..strokeWidth = 3
        ..color = amber.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => oldDelegate.sweep != sweep;
}
