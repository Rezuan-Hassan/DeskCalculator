class CourseItem {
  const CourseItem({
    required this.id,
    this.code = '',
    this.credits,
    this.gradePoint,
  });

  final String id;
  final String code;
  final double? credits;
  final double? gradePoint;

  bool get isValidForCalculation =>
      credits != null &&
      credits! > 0 &&
      gradePoint != null &&
      gradePoint! >= 0.0 &&
      gradePoint! <= 4.0;

  double get qualityPoints =>
      isValidForCalculation ? credits! * gradePoint! : 0.0;

  CourseItem copyWith({
    String? id,
    String? code,
    double? credits,
    bool clearCredits = false,
    double? gradePoint,
    bool clearGradePoint = false,
  }) {
    return CourseItem(
      id: id ?? this.id,
      code: code ?? this.code,
      credits: clearCredits ? null : (credits ?? this.credits),
      gradePoint: clearGradePoint ? null : (gradePoint ?? this.gradePoint),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'credits': credits,
        'gradePoint': gradePoint,
      };

  factory CourseItem.fromJson(Map<String, dynamic> json) {
    return CourseItem(
      id: (json['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
      code: (json['code'] as String?) ?? '',
      credits: (json['credits'] as num?)?.toDouble(),
      gradePoint: (json['gradePoint'] as num?)?.toDouble(),
    );
  }
}

class SemesterRecord {
  const SemesterRecord({
    required this.id,
    required this.name,
    required this.courses,
    required this.createdAt,
  });

  final String id;
  final String name;
  final List<CourseItem> courses;
  final DateTime createdAt;

  double get totalCredits {
    double sum = 0.0;
    for (final c in courses) {
      if (c.isValidForCalculation) {
        sum += c.credits!;
      }
    }
    return sum;
  }

  double get totalQualityPoints {
    double sum = 0.0;
    for (final c in courses) {
      if (c.isValidForCalculation) {
        sum += c.qualityPoints;
      }
    }
    return sum;
  }

  double get sgpa {
    final credits = totalCredits;
    if (credits <= 0) return 0.0;
    return totalQualityPoints / credits;
  }

  SemesterRecord copyWith({
    String? id,
    String? name,
    List<CourseItem>? courses,
    DateTime? createdAt,
  }) {
    return SemesterRecord(
      id: id ?? this.id,
      name: name ?? this.name,
      courses: courses ?? this.courses,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'courses': courses.map((c) => c.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory SemesterRecord.fromJson(Map<String, dynamic> json) {
    final rawCourses = (json['courses'] as List<dynamic>?) ?? const [];
    return SemesterRecord(
      id: (json['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
      name: (json['name'] as String?) ?? 'Semester',
      courses: rawCourses
          .whereType<Map<String, dynamic>>()
          .map(CourseItem.fromJson)
          .toList(),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? DateTime.now(),
    );
  }
}

class AcademicBaseline {
  const AcademicBaseline({
    this.previousCgpa,
    this.previousCredits,
    this.targetCgpa,
    this.upcomingCredits,
  });

  final double? previousCgpa;
  final double? previousCredits;
  final double? targetCgpa;
  final double? upcomingCredits;

  bool get hasValidPrevious =>
      previousCgpa != null &&
      previousCgpa! >= 0.0 &&
      previousCgpa! <= 4.0 &&
      previousCredits != null &&
      previousCredits! > 0;

  AcademicBaseline copyWith({
    double? previousCgpa,
    bool clearPreviousCgpa = false,
    double? previousCredits,
    bool clearPreviousCredits = false,
    double? targetCgpa,
    bool clearTargetCgpa = false,
    double? upcomingCredits,
    bool clearUpcomingCredits = false,
  }) {
    return AcademicBaseline(
      previousCgpa: clearPreviousCgpa ? null : (previousCgpa ?? this.previousCgpa),
      previousCredits: clearPreviousCredits ? null : (previousCredits ?? this.previousCredits),
      targetCgpa: clearTargetCgpa ? null : (targetCgpa ?? this.targetCgpa),
      upcomingCredits: clearUpcomingCredits ? null : (upcomingCredits ?? this.upcomingCredits),
    );
  }

  Map<String, dynamic> toJson() => {
        'previousCgpa': previousCgpa,
        'previousCredits': previousCredits,
        'targetCgpa': targetCgpa,
        'upcomingCredits': upcomingCredits,
      };

  factory AcademicBaseline.fromJson(Map<String, dynamic> json) {
    return AcademicBaseline(
      previousCgpa: (json['previousCgpa'] as num?)?.toDouble(),
      previousCredits: (json['previousCredits'] as num?)?.toDouble(),
      targetCgpa: (json['targetCgpa'] as num?)?.toDouble(),
      upcomingCredits: (json['upcomingCredits'] as num?)?.toDouble(),
    );
  }
}

class CgpaSummary {
  const CgpaSummary({
    required this.cumulativeCgpa,
    required this.totalCredits,
    required this.totalSemesters,
    this.requiredSgpa,
  });

  final double cumulativeCgpa;
  final double totalCredits;
  final int totalSemesters;
  final double? requiredSgpa;

  static CgpaSummary compute({
    required List<SemesterRecord> savedSemesters,
    required AcademicBaseline baseline,
  }) {
    double totalPoints = 0.0;
    double totalCredits = 0.0;

    if (baseline.hasValidPrevious) {
      totalCredits += baseline.previousCredits!;
      totalPoints += baseline.previousCgpa! * baseline.previousCredits!;
    }

    for (final sem in savedSemesters) {
      totalCredits += sem.totalCredits;
      totalPoints += sem.totalQualityPoints;
    }

    final cumulative = totalCredits > 0 ? totalPoints / totalCredits : 0.0;

    double? required;
    if (baseline.targetCgpa != null &&
        baseline.targetCgpa! >= 0.0 &&
        baseline.targetCgpa! <= 4.0 &&
        baseline.upcomingCredits != null &&
        baseline.upcomingCredits! > 0) {
      final neededPoints =
          baseline.targetCgpa! * (totalCredits + baseline.upcomingCredits!) -
              totalPoints;
      required = neededPoints / baseline.upcomingCredits!;
    }

    return CgpaSummary(
      cumulativeCgpa: cumulative,
      totalCredits: totalCredits,
      totalSemesters: savedSemesters.length,
      requiredSgpa: required,
    );
  }
}
