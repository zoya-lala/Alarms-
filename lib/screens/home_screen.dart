import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:alarm/alarm.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/alarm_item.dart';
// AlarmType is defined in alarm_item.dart
import '../services/alarm_service.dart';
import '../services/json_import_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<AlarmItem> alarms = [];
  Set<int> ringingIds = {};
  Set<int> dismissedIds = {};
  bool isLoading = false;
  StreamSubscription<AlarmSettings>? _alarmSubscription;

  static const _alarmsKey = 'saved_alarms';
  static const _dismissedKey = 'dismissed_ids';

  @override
  void initState() {
    super.initState();
    _loadFromPrefs(); // ← load on startup
    _alarmSubscription = Alarm.ringStream.stream.listen((alarmSettings) {
      setState(() => ringingIds.add(alarmSettings.id));
    });
  }

  @override
  void dispose() {
    _alarmSubscription?.cancel();
    super.dispose();
  }

  // ── Persistence ───────────────────────────────────────────────

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final alarmsJson = prefs.getString(_alarmsKey);
    final dismissedList = prefs.getStringList(_dismissedKey) ?? [];

    if (alarmsJson != null) {
      final List<dynamic> decoded = jsonDecode(alarmsJson);
      setState(() {
        alarms = decoded.map((e) => AlarmItem.fromJson(e)).toList();
        dismissedIds = dismissedList.map((e) => int.parse(e)).toSet();
      });
    }
  }

  Future<void> _saveAlarms(List<AlarmItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _alarmsKey,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> _saveDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _dismissedKey,
      dismissedIds.map((e) => e.toString()).toList(),
    );
  }

  Future<void> _clearPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_alarmsKey);
    await prefs.remove(_dismissedKey);
  }

  // ── Actions ───────────────────────────────────────────────────

  Future<void> _requestPermissions() async {
    await Permission.notification.request();
    if (Platform.isAndroid) {
      await Permission.scheduleExactAlarm.request();
      await Permission.ignoreBatteryOptimizations.request();
    }
  }

  Future<void> importFile() async {
    await _requestPermissions();
    setState(() => isLoading = true);

    try {
      final importedAlarms = await JsonImportService.importJson();

      if (importedAlarms.isEmpty) {
        _showSnackBar('No alarms found or file cancelled.');
        return;
      }

      await AlarmService.cancelAll(alarms);
      await AlarmService.scheduleAll(importedAlarms);
      await _saveAlarms(importedAlarms); // ← save after import

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_dismissedKey); // ← reset dismissed on new import

      final skipped =
          importedAlarms.where((a) => !a.time.isAfter(DateTime.now())).length;
      final scheduled = importedAlarms.length - skipped;

      setState(() {
        alarms = importedAlarms;
        ringingIds.clear();
        dismissedIds.clear();
      });

      _showSnackBar(
        skipped > 0
            ? '$scheduled alarm(s) scheduled. $skipped skipped (past).'
            : '$scheduled alarm(s) scheduled successfully.',
      );
    } catch (e) {
      _showSnackBar('Error reading file: $e');
    } finally {
      setState(() => isLoading = false);
    }
  }

  Future<void> _dismissAlarm(AlarmItem alarm) async {
    await Alarm.stop(alarm.id);
    setState(() {
      ringingIds.remove(alarm.id);
      dismissedIds.add(alarm.id);
    });
    await _saveDismissed(); // ← save dismissed state
  }

  Future<void> _cancelAll() async {
    await AlarmService.cancelAll(alarms);
    await _clearPrefs(); // ← clear storage
    setState(() {
      alarms = [];
      ringingIds.clear();
      dismissedIds.clear();
    });
    _showSnackBar('All alarms cancelled.');
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  _AlarmStatus _statusOf(AlarmItem alarm) {
    if (dismissedIds.contains(alarm.id)) return _AlarmStatus.done;
    if (ringingIds.contains(alarm.id)) return _AlarmStatus.ringing;
    if (!alarm.time.isAfter(DateTime.now())) return _AlarmStatus.passed;
    return _AlarmStatus.scheduled;
  }

  // ── UI ────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBFBFD),
      appBar: AppBar(
        title: const Text('Nayakawadi Alarm',
            style: TextStyle(
                fontWeight: FontWeight.w900,
                color: Colors.black,
                fontSize: 24)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (alarms.isNotEmpty)
            IconButton(
              onPressed: _cancelAll,
              icon:
                  const Icon(Icons.delete_sweep_rounded, color: Colors.black54),
            ),
        ],
      ),
      body: Stack(
        children: [
          alarms.isEmpty ? _buildEmptyState() : _buildAlarmList(),
          if (alarms.isNotEmpty)
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 30),
                child: _buildImportPill(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 120,
              width: 120,
              decoration: BoxDecoration(
                color: Colors.blueAccent.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.cloud_download_rounded,
                  size: 60, color: Colors.blueAccent),
            ),
            const SizedBox(height: 24),
            const Text('Ready to Schedule?',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            const Text(
              'Import your JSON configuration to set your alarms automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey, fontSize: 16),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: 240,
              height: 60,
              child: ElevatedButton(
                onPressed: isLoading ? null : importFile,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(30)),
                  elevation: 8,
                ),
                child: isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('IMPORT JSON',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlarmList() {
    final now = DateTime.now();
    // Only show future alarms + ones that are ringing/done (not silently passed)
    final visible = alarms.where((a) {
      if (ringingIds.contains(a.id)) return true;
      if (dismissedIds.contains(a.id)) return false; // hide done ones too
      return a.time.isAfter(now);
    }).toList()
      ..sort((a, b) => a.time.compareTo(b.time));

    if (visible.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline,
                size: 64, color: Colors.green.shade300),
            const SizedBox(height: 12),
            Text('All done for today!',
                style: TextStyle(
                    color: Colors.grey.shade500,
                    fontSize: 18,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('Import a new JSON to schedule more.',
                style: TextStyle(color: Colors.grey.shade400)),
          ],
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 100),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final alarm = visible[index];
        final status = _statusOf(alarm);
        return _AlarmCard(
          alarm: alarm,
          status: status,
          onDismiss: () => _dismissAlarm(alarm),
        );
      },
    );
  }

  Widget _buildImportPill() {
    return GestureDetector(
      onTap: isLoading ? null : importFile,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(50),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.3),
                blurRadius: 20,
                offset: const Offset(0, 10))
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
            else
              const Icon(Icons.add, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            const Text('Import More',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _AlarmCard extends StatelessWidget {
  final AlarmItem alarm;
  final _AlarmStatus status;
  final VoidCallback onDismiss;

  const _AlarmCard(
      {required this.alarm, required this.status, required this.onDismiss});

  @override
  Widget build(BuildContext context) {
    final isRinging = status == _AlarmStatus.ringing;
    final isPassed =
        status == _AlarmStatus.passed || status == _AlarmStatus.done;

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: isRinging ? Colors.red.shade50 : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 5))
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: isPassed
                              ? Colors.grey.shade200
                              : Colors.blueAccent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          DateFormat('EEEE').format(alarm.time).toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: isPassed ? Colors.grey : Colors.blueAccent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        DateFormat('MMM d, yyyy').format(alarm.time),
                        style: TextStyle(
                            color: Colors.grey.shade500,
                            fontSize: 12,
                            fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    DateFormat('hh:mm a').format(alarm.time),
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w900,
                      color: isPassed ? Colors.grey : Colors.black,
                      decoration: status == _AlarmStatus.done
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: alarm.type == AlarmType.start
                              ? Colors.green.withOpacity(0.15)
                              : Colors.orange.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          alarm.type == AlarmType.start ? 'START' : 'END',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: alarm.type == AlarmType.start
                                ? Colors.green.shade700
                                : Colors.orange.shade700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          alarm.title,
                          style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 15,
                              fontWeight: FontWeight.w500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            _buildActionArea(),
          ],
        ),
      ),
    );
  }

  Widget _buildActionArea() {
    if (status == _AlarmStatus.ringing) {
      return ElevatedButton(
        onPressed: onDismiss,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.redAccent,
          shape: const CircleBorder(),
          padding: const EdgeInsets.all(16),
        ),
        child: const Icon(Icons.stop, color: Colors.white, size: 28),
      );
    }

    return Column(
      children: [
        Icon(
          status == _AlarmStatus.done ? Icons.check_circle : Icons.alarm,
          color:
              status == _AlarmStatus.done ? Colors.green : Colors.grey.shade300,
          size: 28,
        ),
        const SizedBox(height: 4),
        Text(
          status == _AlarmStatus.done ? 'DONE' : 'SET',
          style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Colors.grey.shade400),
        )
      ],
    );
  }
}

enum _AlarmStatus { scheduled, ringing, done, passed }
