// Pindai QR kotak atau label tabung; mengembalikan teks QR.
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../src/i18n.dart';
import 'common.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  final ctl = MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates);
  bool done = false;

  @override
  void dispose() {
    ctl.dispose();
    super.dispose();
  }

  void _hit(BarcodeCapture c) {
    if (done) return;
    for (final b in c.barcodes) {
      final v = b.rawValue;
      if (v != null && v.trim().isNotEmpty) {
        done = true;
        Navigator.pop(context, v.trim());
        return;
      }
    }
  }

  Future<void> _manual() async {
    final v = await prompt(context, 'Ketik kode kotak', hint: 'mis. K1A2B3', ok: 'Buka');
    if (v != null && v.trim().isNotEmpty && mounted) {
      done = true;
      Navigator.pop(context, v.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(tr('Scan QR label')),
        actions: [
          IconButton(tooltip: tr('Lampu'), onPressed: () => ctl.toggleTorch(), icon: const Icon(Icons.flashlight_on_outlined)),
          IconButton(tooltip: tr('Ganti kamera'), onPressed: () => ctl.switchCamera(), icon: const Icon(Icons.cameraswitch_outlined)),
        ],
      ),
      body: Stack(children: [
        MobileScanner(
          controller: ctl,
          onDetect: _hit,
          errorBuilder: (c, e) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(
                tr(e.errorCode == MobileScannerErrorCode.permissionDenied
                    ? 'Izin kamera ditolak. Izinkan kamera untuk CryoPeta di pengaturan HP.'
                    : 'Kamera tidak ditemukan di perangkat ini.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ),
        ),
        Center(
          child: Container(
            width: 240,
            height: 240,
            decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 3), borderRadius: BorderRadius.circular(24)),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 32,
          child: SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('Arahkan kamera ke QR di label kotak atau tabung'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 15)),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                onPressed: _manual,
                child: Text(tr('Ketik kode')),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
