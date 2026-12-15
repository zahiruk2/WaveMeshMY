import 'package:flutter/services.dart';

const offlineDbFileName = 'mcc502_offline.db';

Future<String> offlineDbTargetPath() =>
    throw UnsupportedError('offline tower database requires a mobile device');

Future<void> ensureOfflineDbCopied(ByteData assetBytes) =>
    throw UnsupportedError('offline tower database requires a mobile device');
