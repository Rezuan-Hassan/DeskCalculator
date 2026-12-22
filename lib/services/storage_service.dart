import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/calculation_history.dart';
import '../models/semester_model.dart';

class StorageService {
  static const String _historyKey = 'calc_history_v1';
  static const String _semestersKey = 'cgpa_semesters_v1';
  static const String _baselineKey = 'cgpa_baseline_v1';
  static const String _draftSemesterKey = 'cgpa_draft_semester_v1';
  static const String _useRadiansKey = 'calc_use_radians_v1';
  static const int _maxHistoryItems = 100;

  Future<List<CalculationHistoryItem>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_historyKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(CalculationHistoryItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<CalculationHistoryItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final capped = items.take(_maxHistoryItems).toList();
    final encoded = jsonEncode(capped.map((e) => e.toJson()).toList());
    await prefs.setString(_historyKey, encoded);
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_historyKey);
  }

  Future<List<SemesterRecord>> loadSemesters() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_semestersKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(SemesterRecord.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSemesters(List<SemesterRecord> semesters) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(semesters.map((e) => e.toJson()).toList());
    await prefs.setString(_semestersKey, encoded);
  }

  Future<AcademicBaseline> loadBaseline() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_baselineKey);
    if (raw == null || raw.isEmpty) return const AcademicBaseline();
    try {
      return AcademicBaseline.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AcademicBaseline();
    }
  }

  Future<void> saveBaseline(AcademicBaseline baseline) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baselineKey, jsonEncode(baseline.toJson()));
  }

  Future<SemesterRecord?> loadDraftSemester() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_draftSemesterKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return SemesterRecord.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDraftSemester(SemesterRecord? semester) async {
    final prefs = await SharedPreferences.getInstance();
    if (semester == null) {
      await prefs.remove(_draftSemesterKey);
      return;
    }
    await prefs.setString(_draftSemesterKey, jsonEncode(semester.toJson()));
  }

  Future<bool> loadUseRadians() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_useRadiansKey) ?? false;
  }

  Future<void> saveUseRadians(bool useRadians) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_useRadiansKey, useRadians);
  }
}
