class AlarmItem {
  final int id;
  final String title;
  final DateTime time;
  final AlarmType type; // start or end

  AlarmItem({
    required this.id,
    required this.title,
    required this.time,
    required this.type,
  });

  factory AlarmItem.fromJson(Map<String, dynamic> json) {
    final time = DateTime.parse(json['time']);
    return AlarmItem(
      id: json['id'],
      title: json['title'],
      time: time,
      type: AlarmType.values.byName(json['type']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'time': time.toIso8601String(),
        'type': type.name,
      };

  /// Creates start + end AlarmItems from a task JSON object
  static List<AlarmItem> fromTaskJson(Map<String, dynamic> task) {
    final date = task['date'] as String;
    final startTime = task['startTime'] as String;
    final endTime = task['endTime'] as String;
    final title = task['title'] as String;

    final start = DateTime.parse('${date}T$startTime');
    final end = DateTime.parse('${date}T$endTime');

    // Generate stable unique int IDs from the UUID string
    final baseId = task['id'].hashCode.abs();

    return [
      AlarmItem(
        id: baseId,
        title: title,
        time: start,
        type: AlarmType.start,
      ),
      AlarmItem(
        id: baseId + 1,
        title: title,
        time: end,
        type: AlarmType.end,
      ),
    ];
  }
}

enum AlarmType { start, end }
