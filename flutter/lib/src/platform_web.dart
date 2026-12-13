// Versi web (dipakai untuk pratinjau dan screenshot di CI). Data disimpan di shared_preferences.
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

Future<String?> readDb() async => (await SharedPreferences.getInstance()).getString('cryopeta.db');

Future<void> writeDb(String json) async => (await SharedPreferences.getInstance()).setString('cryopeta.db', json);

Future<String> saveToDownloads(String name, Uint8List bytes, String mime) async => name;

Future<String> tempFile(String name, Uint8List bytes) async => name;

Future<Uint8List> readFileBytes(String path) async => Uint8List(0);

bool get isAndroid => false;

Future<bool> canInstallPackages() async => false;

Future<void> openInstallSettings() async {}

Future<void> installApk(String path) async {}

Future<String> appVersion() async => '';

Future<String> downloadTo(String url, String name, void Function(double) onProgress) async =>
    throw UnsupportedError('web');
