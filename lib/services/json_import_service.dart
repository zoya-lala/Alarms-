import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../models/alarm_item.dart';

class JsonImportService {
  static Future<List<AlarmItem>> importJson() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );

    if (result == null) return [];

    final path = result.files.single.path;
    if (path == null) return [];

    final content = await File(path).readAsString();
    final Map<String, dynamic> json = jsonDecode(content);

    // Support both formats:
    // 1. New format: { "tasks": [...] }
    // 2. Old simple format: [ { "title": ..., "time": ... } ]
    if (json.containsKey('tasks')) {
      final List<dynamic> tasks = json['tasks'];
      return tasks.expand((task) => AlarmItem.fromTaskJson(task)).toList();
    }

    // Fallback: old simple array format
    final List<dynamic> simple = jsonDecode(content);
    return simple.map((e) => AlarmItem.fromJson(e)).toList();
  }
}
