import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const MethodChannel _ch = MethodChannel('id.tragulus.cryopeta/native');

Future<File> _dbFile() async {
  final d = await getApplicationDocumentsDirectory();
  return File('${d.path}/cryopeta-data.json');
}

Future<String?> readDb() async {
  final f = await _dbFile();
  if (!await f.exists()) return null;
  return f.readAsString();
}

Future<void> writeDb(String json) async {
  final f = await _dbFile();
  final tmp = File('${f.path}.tmp');
  await tmp.writeAsString(json, flush: true);
  await tmp.rename(f.path);
}

/// Simpan berkas ke folder Download/CryoPeta (Android) lalu kembalikan nama yang tampil ke pengguna.
Future<String> saveToDownloads(String name, Uint8List bytes, String mime) async {
  if (Platform.isAndroid) {
    try {
      final r = await _ch.invokeMethod<String>('saveDownload', {'name': name, 'bytes': bytes, 'mime': mime});
      if (r != null) return r;
    } catch (_) {}
  }
  final d = await getApplicationDocumentsDirectory();
  final f = File('${d.path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  return f.path;
}

/// Berkas sementara untuk dibagikan.
Future<String> tempFile(String name, Uint8List bytes) async {
  final d = await getTemporaryDirectory();
  final dir = Directory('${d.path}/share');
  await dir.create(recursive: true);
  final f = File('${dir.path}/$name');
  await f.writeAsBytes(bytes, flush: true);
  return f.path;
}

Future<Uint8List> readFileBytes(String path) => File(path).readAsBytes();

bool get isAndroid => Platform.isAndroid;

Future<bool> canInstallPackages() async {
  if (!Platform.isAndroid) return false;
  return await _ch.invokeMethod<bool>('canInstall') ?? false;
}

Future<void> openInstallSettings() => _ch.invokeMethod('openInstallSettings');

Future<void> installApk(String path) => _ch.invokeMethod('installApk', {'path': path});

Future<String> appVersion() async {
  try {
    return await _ch.invokeMethod<String>('version') ?? '';
  } catch (_) {
    return '';
  }
}

/// Unduh berkas dengan laporan kemajuan 0..1.
Future<String> downloadTo(String url, String name, void Function(double) onProgress) async {
  final d = await getTemporaryDirectory();
  final dir = Directory('${d.path}/update');
  await dir.create(recursive: true);
  final f = File('${dir.path}/$name');
  final part = File('${f.path}.part');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('User-Agent', 'CryoPeta-Android');
    final res = await req.close();
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
    final total = res.contentLength;
    var got = 0;
    final sink = part.openWrite();
    await for (final chunk in res) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0) onProgress(got / total);
    }
    await sink.close();
    if (total > 0 && await part.length() != total) throw Exception('unduhan tidak lengkap');
    if (await f.exists()) await f.delete();
    await part.rename(f.path);
    return f.path;
  } finally {
    client.close();
  }
}
