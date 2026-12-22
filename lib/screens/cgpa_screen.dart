import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/semester_model.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_key.dart';

class _CourseRowControllers {
  _CourseRowControllers({
    required this.id,
    String code = '',
    double? credits,
    double? gradePoint,
  })  : codeController = TextEditingController(text: code),
        creditsController = TextEditingController(
          text: credits == null ? '' : _formatCompact(credits),
        ),
        cgController = TextEditingController(
          text: gradePoint == null ? '' : _formatCompact(gradePoint),
        );

  final String id;
  final TextEditingController codeController;
  final TextEditingController creditsController;
  final TextEditingController cgController;

  double? get parsedCredits => double.tryParse(creditsController.text.trim());
  double? get parsedCg => double.tryParse(cgController.text.trim());

  bool get hasCgOutOfRange {
    final v = parsedCg;
    return v != null && (v < 0.0 || v > 4.0);
  }

  CourseItem toCourseItem() => CourseItem(
        id: id,
        code: codeController.text.trim(),
        credits: parsedCredits,
        gradePoint: parsedCg,
      );

  void dispose() {
    codeController.dispose();
    creditsController.dispose();
    cgController.dispose();
  }

  static String _formatCompact(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toString();
  }
}

class CgpaScreen extends StatefulWidget {
  const CgpaScreen({super.key});

  @override
  State<CgpaScreen> createState() => _CgpaScreenState();
}

class _CgpaScreenState extends State<CgpaScreen> {
  final StorageService _storage = StorageService();
  final TextEditingController _semesterNameController = TextEditingController();
  final TextEditingController _prevCgpaController = TextEditingController();
  final TextEditingController _prevCreditsController = TextEditingController();
  final TextEditingController _targetCgpaController = TextEditingController();
  final TextEditingController _upcomingCreditsController =
      TextEditingController();

  final List<_CourseRowControllers> _courseRows = [];
  List<SemesterRecord> _savedSemesters = [];
  AcademicBaseline _baseline = const AcademicBaseline();
  String? _editingSemesterId;
  bool _plannerExpanded = false;
  bool _loading = true;
  Timer? _draftSaveDebounce;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    final semesters = await _storage.loadSemesters();
    final baseline = await _storage.loadBaseline();
    final draft = await _storage.loadDraftSemester();

    if (!mounted) return;
    _savedSemesters = semesters;
    _baseline = baseline;

    _prevCgpaController.text =
        baseline.previousCgpa == null ? '' : _fmtNum(baseline.previousCgpa!);
    _prevCreditsController.text = baseline.previousCredits == null
        ? ''
        : _fmtNum(baseline.previousCredits!);
    _targetCgpaController.text =
        baseline.targetCgpa == null ? '' : _fmtNum(baseline.targetCgpa!);
    _upcomingCreditsController.text = baseline.upcomingCredits == null
        ? ''
        : _fmtNum(baseline.upcomingCredits!);

    if (draft != null && draft.courses.isNotEmpty) {
      _semesterNameController.text = draft.name;
      for (final c in draft.courses) {
        _courseRows.add(_CourseRowControllers(
          id: c.id,
          code: c.code,
          credits: c.credits,
          gradePoint: c.gradePoint,
        ));
      }
    } else {
      _resetEditorToNewSemester(saveDraft: false);
    }

    setState(() => _loading = false);
  }

  @override
  void dispose() {
    _draftSaveDebounce?.cancel();
    _semesterNameController.dispose();
    _prevCgpaController.dispose();
    _prevCreditsController.dispose();
    _targetCgpaController.dispose();
    _upcomingCreditsController.dispose();
    for (final row in _courseRows) {
      row.dispose();
    }
    super.dispose();
  }

  String _fmtNum(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toString();
  }

  String _fmtCredits(double value) {
    if ((value - value.round()).abs() < 1e-6) {
      return value.round().toString();
    }
    final s = value.toStringAsFixed(2);
    return s.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  SemesterRecord _buildCurrentSemesterRecord() {
    return SemesterRecord(
      id: _editingSemesterId ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: _semesterNameController.text.trim().isEmpty
          ? 'Semester ${_savedSemesters.length + 1}'
          : _semesterNameController.text.trim(),
      courses: _courseRows.map((r) => r.toCourseItem()).toList(),
      createdAt: DateTime.now(),
    );
  }

  void _onCourseFieldChanged() {
    setState(() {});
    _scheduleDraftSave();
  }

  void _scheduleDraftSave() {
    if (_editingSemesterId != null) return;
    _draftSaveDebounce?.cancel();
    _draftSaveDebounce = Timer(const Duration(milliseconds: 350), () {
      _storage.saveDraftSemester(_buildCurrentSemesterRecord());
    });
  }

  void _onBaselineChanged() {
    final prevCgpa = double.tryParse(_prevCgpaController.text.trim());
    final prevCredits = double.tryParse(_prevCreditsController.text.trim());
    final targetCgpa = double.tryParse(_targetCgpaController.text.trim());
    final upcomingCredits =
        double.tryParse(_upcomingCreditsController.text.trim());

    final updated = AcademicBaseline(
      previousCgpa: prevCgpa,
      previousCredits: prevCredits,
      targetCgpa: targetCgpa,
      upcomingCredits: upcomingCredits,
    );
    setState(() => _baseline = updated);
    _storage.saveBaseline(updated);
  }

  void _addCourseRow() {
    HapticFeedback.lightImpact();
    setState(() {
      _courseRows.add(
        _CourseRowControllers(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
        ),
      );
    });
    _scheduleDraftSave();
  }

  void _removeCourseRow(int index) {
    HapticFeedback.lightImpact();
    if (_courseRows.length == 1) {
      _courseRows[0].codeController.clear();
      _courseRows[0].creditsController.clear();
      _courseRows[0].cgController.clear();
      setState(() {});
      _scheduleDraftSave();
      return;
    }
    final removed = _courseRows.removeAt(index);
    removed.dispose();
    setState(() {});
    _scheduleDraftSave();
  }

  void _resetEditorToNewSemester({bool saveDraft = true}) {
    for (final row in _courseRows) {
      row.dispose();
    }
    _courseRows.clear();
    _editingSemesterId = null;
    _semesterNameController.text = 'Semester ${_savedSemesters.length + 1}';
    for (int i = 0; i < 3; i++) {
      _courseRows.add(
        _CourseRowControllers(
          id: '${DateTime.now().microsecondsSinceEpoch}_$i',
        ),
      );
    }
    if (saveDraft) {
      _storage.saveDraftSemester(null);
    }
  }

  Future<void> _saveSemester() async {
    FocusScope.of(context).unfocus();
    final record = _buildCurrentSemesterRecord();

    final hasOutOfRange = _courseRows.any((r) => r.hasCgOutOfRange);
    if (hasOutOfRange) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('CG values must be between 0.00 and 4.00')),
      );
      return;
    }

    if (record.totalCredits <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one course with valid credits and CG'),
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();

    final updated = [..._savedSemesters];
    if (_editingSemesterId != null) {
      final idx = updated.indexWhere((s) => s.id == _editingSemesterId);
      if (idx != -1) {
        updated[idx] = record.copyWith(createdAt: updated[idx].createdAt);
      } else {
        updated.add(record);
      }
    } else {
      updated.add(record);
    }

    await _storage.saveSemesters(updated);
    await _storage.saveDraftSemester(null);

    if (!mounted) return;
    setState(() {
      _savedSemesters = updated;
      _resetEditorToNewSemester(saveDraft: false);
    });
  }

  void _editSavedSemester(SemesterRecord semester) {
    HapticFeedback.lightImpact();
    for (final row in _courseRows) {
      row.dispose();
    }
    _courseRows.clear();
    _editingSemesterId = semester.id;
    _semesterNameController.text = semester.name;
    for (final c in semester.courses) {
      _courseRows.add(
        _CourseRowControllers(
          id: c.id,
          code: c.code,
          credits: c.credits,
          gradePoint: c.gradePoint,
        ),
      );
    }
    if (_courseRows.isEmpty) {
      _courseRows.add(
        _CourseRowControllers(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
        ),
      );
    }
    setState(() {});
  }

  Future<void> _deleteSavedSemester(SemesterRecord semester) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text(
          'Delete ${semester.name}?',
          style: AppTheme.textStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Cumulative CGPA will be recalculated immediately.',
          style: AppTheme.textStyle(fontSize: 14, color: AppColors.muted),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              'Cancel',
              style: AppTheme.textStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              'Delete',
              style: AppTheme.textStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.accent,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    HapticFeedback.mediumImpact();

    final updated = _savedSemesters.where((s) => s.id != semester.id).toList();
    await _storage.saveSemesters(updated);

    if (!mounted) return;
    setState(() {
      _savedSemesters = updated;
      if (_editingSemesterId == semester.id) {
        _resetEditorToNewSemester(saveDraft: false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.accent,
          strokeWidth: 2.5,
        ),
      );
    }

    final currentSem = _buildCurrentSemesterRecord();
    final summary = CgpaSummary.compute(
      savedSemesters: _savedSemesters,
      baseline: _baseline,
    );
    final currentSgpaText = currentSem.sgpa.toStringAsFixed(2);
    final isEditing = _editingSemesterId != null;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          _buildCumulativeCard(summary),
          const SizedBox(height: 14),
          _buildCurrentSemesterCard(currentSem, currentSgpaText, isEditing),
          const SizedBox(height: 14),
          // Full-width burnt terracotta save button
          TactileKey(
            onTap: _saveSemester,
            backgroundColor: AppColors.accent,
            pressedColor: const Color(0xFFC24E20),
            borderRadius: 999,
            elevated: false,
            hapticType: KeyHapticType.medium,
            padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
            child: Text(
              isEditing
                  ? 'Update Semester — SGPA: $currentSgpaText'
                  : 'Save Semester — SGPA: $currentSgpaText',
              style: AppTheme.textStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                tabular: true,
              ),
            ),
          ),
          const SizedBox(height: 16),
          _buildSavedHistoryCard(),
        ],
      ),
    );
  }

  Widget _buildCumulativeCard(CgpaSummary summary) {
    final req = summary.requiredSgpa;
    String? targetStatus;
    Color targetStatusColor = AppColors.muted;

    if (req != null) {
      if (req <= 0) {
        targetStatus = 'Target already reached';
        targetStatusColor = AppColors.success;
      } else if (req > 4.0) {
        targetStatus =
            'Need ${req.toStringAsFixed(2)} SGPA (above 4.00 max)';
        targetStatusColor = AppColors.accent;
      } else {
        targetStatus = 'Need ${req.toStringAsFixed(2)} SGPA next';
        targetStatusColor = AppColors.primary;
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
      decoration: AppTheme.cardDecoration(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cumulative CGPA',
            style: AppTheme.textStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                summary.cumulativeCgpa.toStringAsFixed(2),
                style: AppTheme.displayStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                  height: 1.05,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Completed Credits: ${_fmtCredits(summary.totalCredits)}  •  Semesters: ${summary.totalSemesters}',
            style: AppTheme.textStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppColors.muted,
              tabular: true,
            ),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: AppColors.border.withValues(alpha: 0.85)),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _plannerExpanded = !_plannerExpanded),
            child: Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _baseline.targetCgpa != null
                          ? 'Target CGPA: ${_baseline.targetCgpa!.toStringAsFixed(2)}'
                          : 'Previous CGPA & Target',
                      style: AppTheme.textStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                        tabular: true,
                      ),
                    ),
                  ),
                  Icon(
                    _plannerExpanded
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: AppColors.muted,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 220),
            crossFadeState: _plannerExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: targetStatus != null
                ? Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      targetStatus,
                      style: AppTheme.textStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: targetStatusColor,
                        tabular: true,
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _LabeledCompactField(
                          label: 'Previous CGPA',
                          hint: 'e.g. 3.70',
                          controller: _prevCgpaController,
                          onChanged: (_) => _onBaselineChanged(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _LabeledCompactField(
                          label: 'Previous Credits',
                          hint: 'e.g. 45',
                          controller: _prevCreditsController,
                          onChanged: (_) => _onBaselineChanged(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _LabeledCompactField(
                          label: 'Target CGPA',
                          hint: 'e.g. 3.85',
                          controller: _targetCgpaController,
                          onChanged: (_) => _onBaselineChanged(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _LabeledCompactField(
                          label: 'Upcoming Credits',
                          hint: 'e.g. 15',
                          controller: _upcomingCreditsController,
                          onChanged: (_) => _onBaselineChanged(),
                        ),
                      ),
                    ],
                  ),
                  if (targetStatus != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        targetStatus,
                        style: AppTheme.textStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: targetStatusColor,
                          tabular: true,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentSemesterCard(
    SemesterRecord currentSem,
    String currentSgpaText,
    bool isEditing,
  ) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: AppTheme.cardDecoration(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _semesterNameController,
                  onChanged: (_) => _scheduleDraftSave(),
                  style: AppTheme.textStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Semester name',
                    hintStyle: AppTheme.textStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: AppColors.placeholder,
                    ),
                  ),
                ),
              ),
              if (isEditing)
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: () {
                    setState(() => _resetEditorToNewSemester(saveDraft: false));
                  },
                  child: Text(
                    'Cancel',
                    style: AppTheme.textStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                )
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'SGPA $currentSgpaText',
                    style: AppTheme.textStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                      tabular: true,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Column headers
          Padding(
            padding: const EdgeInsets.only(left: 2, right: 32, bottom: 6),
            child: Row(
              children: [
                Expanded(
                  flex: 42,
                  child: Text(
                    'Course',
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 24,
                  child: Text(
                    'Credits',
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 24,
                  child: Text(
                    'CG',
                    style: AppTheme.textStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Editable rows
          for (int i = 0; i < _courseRows.length; i++) ...[
            _buildCourseRow(i, _courseRows[i]),
            if (i < _courseRows.length - 1) const SizedBox(height: 8),
          ],
          const SizedBox(height: 14),
          // Dashed "+ Add Course" button
          _DashedAddButton(
            label: '+ Add Course',
            onTap: _addCourseRow,
          ),
          if (currentSem.totalCredits > 0) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                '${_fmtCredits(currentSem.totalCredits)} Credits  •  Current SGPA: $currentSgpaText',
                style: AppTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                  tabular: true,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCourseRow(int index, _CourseRowControllers row) {
    final cgInvalid = row.hasCgOutOfRange;
    return Row(
      children: [
        Expanded(
          flex: 42,
          child: _RowInputBox(
            controller: row.codeController,
            hint: 'CSE 311',
            keyboardType: TextInputType.text,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => _onCourseFieldChanged(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 24,
          child: _RowInputBox(
            controller: row.creditsController,
            hint: '3',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
            ],
            tabular: true,
            onChanged: (_) => _onCourseFieldChanged(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 24,
          child: _RowInputBox(
            controller: row.cgController,
            hint: '3.75',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
            ],
            tabular: true,
            hasError: cgInvalid,
            onChanged: (_) => _onCourseFieldChanged(),
          ),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          onTap: () => _removeCourseRow(index),
          child: SizedBox(
            width: 28,
            height: 36,
            child: Icon(
              Icons.close_rounded,
              size: 17,
              color: AppColors.muted.withValues(alpha: 0.78),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSavedHistoryCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: AppTheme.cardDecoration(radius: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Saved Semesters',
                style: AppTheme.textStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Icon(
                Icons.history_rounded,
                size: 19,
                color: AppColors.muted.withValues(alpha: 0.8),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_savedSemesters.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'Saved semesters will appear here.',
                style: AppTheme.textStyle(
                  fontSize: 13.5,
                  color: AppColors.muted,
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _savedSemesters.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: AppColors.border.withValues(alpha: 0.75),
              ),
              itemBuilder: (context, index) {
                final sem = _savedSemesters[index];
                final isSelected = _editingSemesterId == sem.id;
                return InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _editSavedSemester(sem),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sem.name,
                                style: AppTheme.textStyle(
                                  fontSize: 14.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                  color: isSelected
                                      ? AppColors.accent
                                      : AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_fmtCredits(sem.totalCredits)} Credits',
                                style: AppTheme.textStyle(
                                  fontSize: 12.5,
                                  color: AppColors.muted,
                                  tabular: true,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          'SGPA ${sem.sgpa.toStringAsFixed(2)}',
                          style: AppTheme.textStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                            tabular: true,
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          constraints: const BoxConstraints(),
                          padding: const EdgeInsets.all(6),
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppColors.muted.withValues(alpha: 0.8),
                          ),
                          onPressed: () => _deleteSavedSemester(sem),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _RowInputBox extends StatelessWidget {
  const _RowInputBox({
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.keyboardType = TextInputType.text,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.tabular = false,
    this.hasError = false,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final TextInputType keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final bool tabular;
  final bool hasError;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: hasError
              ? AppColors.accent
              : AppColors.border.withValues(alpha: 0.7),
          width: hasError ? 1.3 : 0.9,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        inputFormatters: inputFormatters,
        style: AppTheme.textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: hasError ? AppColors.accent : AppColors.primary,
          tabular: tabular,
        ),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          hintText: hint,
          hintStyle: AppTheme.textStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: AppColors.placeholder.withValues(alpha: 0.8),
            tabular: tabular,
          ),
        ),
      ),
    );
  }
}

class _LabeledCompactField extends StatelessWidget {
  const _LabeledCompactField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.onChanged,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 4),
          child: Text(
            label,
            style: AppTheme.textStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ),
        _RowInputBox(
          controller: controller,
          hint: hint,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}$')),
          ],
          tabular: true,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _DashedAddButton extends StatelessWidget {
  const _DashedAddButton({
    required this.label,
    required this.onTap,
  });

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: AppColors.accent.withValues(alpha: 0.55),
          radius: 14,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 11),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.accentSoft.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: AppTheme.textStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.accent,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter({
    required this.color,
    required this.radius,
  });

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );

    const dashWidth = 6.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dashWidth, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}
