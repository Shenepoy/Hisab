import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_logging_service/flutter_logging_service.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Copies the receipt image to app documents/receipts/ and returns the stored path.
Future<String> copyReceiptToAppStorage(String sourcePath) async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final receiptsDir = Directory(path.join(dir.path, 'receipts'));
    if (!await receiptsDir.exists()) {
      await receiptsDir.create(recursive: true);
    }
    final ext = path.extension(sourcePath).isEmpty
        ? '.jpg'
        : path.extension(sourcePath);
    final name = '${const Uuid().v4()}$ext';
    final destPath = path.join(receiptsDir.path, name);
    await File(sourcePath).copy(destPath);
    Log.debug('Receipt stored: $destPath');
    return destPath;
  } catch (e, st) {
    Log.error('Receipt storage failed', error: e, stackTrace: st);
    rethrow;
  }
}

/// Writes receipt [bytes] into app documents/receipts/ with a generated name.
Future<String> writeReceiptBytesToAppStorage(
  Uint8List bytes, {
  String extension = '.jpg',
}) async {
  final dir = await getApplicationDocumentsDirectory();
  final receiptsDir = Directory(path.join(dir.path, 'receipts'));
  if (!await receiptsDir.exists()) {
    await receiptsDir.create(recursive: true);
  }
  var ext = extension.startsWith('.') ? extension : '.$extension';
  final allowed = {'.jpg', '.jpeg', '.png', '.webp', '.gif'};
  if (!allowed.contains(ext.toLowerCase())) {
    ext = '.jpg';
  }
  final name = '${const Uuid().v4()}$ext';
  final destPath = path.join(receiptsDir.path, name);
  try {
    await File(destPath).writeAsBytes(bytes, flush: true);
  } catch (_) {
    await deleteUncommittedReceipt(destPath);
    rethrow;
  }
  Log.debug('Receipt bytes stored: $destPath');
  return destPath;
}

Future<void> deleteUncommittedReceipt(String localPath) async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final receiptsDir = path.normalize(path.join(dir.path, 'receipts'));
    final normalized = path.normalize(localPath);
    if (path.dirname(normalized) != receiptsDir) return;
    final file = File(normalized);
    if (await file.exists()) await file.delete();
  } catch (error, stack) {
    Log.warning(
      'Staged receipt cleanup failed',
      error: error,
      stackTrace: stack,
    );
  }
}

/// Deletes all files under documents/receipts/ (best-effort).
Future<void> clearReceiptAppStorage() async {
  try {
    final dir = await getApplicationDocumentsDirectory();
    final receiptsDir = Directory(path.join(dir.path, 'receipts'));
    if (!await receiptsDir.exists()) return;
    await for (final entity in receiptsDir.list()) {
      try {
        await entity.delete(recursive: true);
      } catch (e) {
        Log.debug('Receipt file delete failed', error: e);
      }
    }
  } catch (e, st) {
    Log.warning('clearReceiptAppStorage failed', error: e, stackTrace: st);
  }
}
