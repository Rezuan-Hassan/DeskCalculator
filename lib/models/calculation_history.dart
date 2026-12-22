class CalculationHistoryItem {
  const CalculationHistoryItem({
    required this.id,
    required this.expression,
    required this.result,
    required this.timestamp,
  });

  final String id;
  final String expression;
  final String result;
  final DateTime timestamp;

  Map<String, dynamic> toJson() => {
        'id': id,
        'expression': expression,
        'result': result,
        'timestamp': timestamp.toIso8601String(),
      };

  factory CalculationHistoryItem.fromJson(Map<String, dynamic> json) {
    return CalculationHistoryItem(
      id: (json['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
      expression: (json['expression'] as String?) ?? '',
      result: (json['result'] as String?) ?? '',
      timestamp: DateTime.tryParse((json['timestamp'] as String?) ?? '') ?? DateTime.now(),
    );
  }
}
