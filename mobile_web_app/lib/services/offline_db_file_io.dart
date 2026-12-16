import 'dart:io';

import 'package:flutter/services.dart' show ByteData;
import 'package:path_provider/path_provider.dart';

const offlineDbFileName = 'mcc502_offline.db';
const discoveredDbFileName = 'wavemesh_discovered.db';

Future<String> offlineDbTargetPath() async {
  final dir = await getApplicationDocumentsDirectory();
  return '${dir.path}/$offlineDbFileName';
}

Future<String> discoveredDbTargetPath() async {
  final dir = await getApplicationDocumentsDirectory();
  return '${dir.path}/$discoveredDbFileName';
}

Future<void> ensureOfflineDbCopied(ByteData assetBytes) async {
  final path = await offlineDbTargetPath();
  final bytes =
      assetBytes.buffer.asUint8List(assetBytes.offsetInBytes, assetBytes.lengthInBytes);
  final file = File(path);
  if (await file.exists()) {
    final size = await file.length();
    if (size == bytes.length) return;
  }
  await file.writeAsBytes(bytes, flush: true);
}
