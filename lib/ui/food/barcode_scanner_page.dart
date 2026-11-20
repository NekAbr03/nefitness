import 'package:flutter/material.dart';
import 'package:flutter_zxing/flutter_zxing.dart';

/// Полноэкранный сканер: возвращает строку штрихкода через `Navigator.pop`.
///
/// Используется ZXing (FOSS), без ML Kit и Google Play Services.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key});

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  bool _handled = false;

  void _onScan(Code code) {
    if (_handled) return;
    final value = code.text?.trim();
    if (!code.isValid || value == null || value.isEmpty) return;
    _handled = true;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Штрихкод'),
      ),
      body: ReaderWidget(
        onScan: _onScan,
        onScanFailure: (_) {},
        codeFormat:
            Format.ean13 |
            Format.ean8 |
            Format.upca |
            Format.upce |
            Format.code128,
        tryHarder: true,
        showFlashlight: true,
        showToggleCamera: true,
        showGallery: false,
        showScannerOverlay: true,
        cropPercent: 0.55,
        resolution: ResolutionPreset.high,
      ),
    );
  }
}
