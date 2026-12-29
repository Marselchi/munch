import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../domain/rules_overrides.dart';

/// Persists local card and rule-block edits in app documents storage so edits
/// survive restarts and sync automatically on LAN join/rejoin.
class RulesOverridesStore {
  static const String _fileName = 'rules_overrides.json';

  static Future<File> _getFile() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/rules_packs');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return File('${dir.path}/$_fileName');
  }

  static Future<RulesOverrides> load() async {
    try {
      final file = await _getFile();
      if (!await file.exists()) return RulesOverrides.empty;
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return RulesOverrides.fromJson(decoded);
      }
    } catch (_) {}
    return RulesOverrides.empty;
  }

  static Future<void> save(RulesOverrides overrides) async {
    final file = await _getFile();
    if (overrides.isEmpty) {
      if (await file.exists()) {
        await file.delete();
      }
      return;
    }
    await file.writeAsString(jsonEncode(overrides.toJson()));
  }

  static Future<void> clear() async {
    try {
      final file = await _getFile();
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
