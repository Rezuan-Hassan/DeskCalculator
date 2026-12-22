import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../logic/calculator_engine.dart';
import '../models/calculation_history.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_key.dart';

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({
    super.key,
    required this.isActive,
  });

  final bool isActive;

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final CalculatorEngine _engine = CalculatorEngine();
  final StorageService _storage = StorageService();
  final TextEditingController _exprController = TextEditingController();
  final FocusNode _exprFocusNode = FocusNode();
  final ScrollController _exprScrollController = ScrollController();

  List<CalculationHistoryItem> _history = [];
  String? _livePreview;
  String? _evaluatedEquation;
  String? _evaluatedResult;
  bool _justEvaluated = false;
  bool _isSecondMode = false;
  bool _isError = false;
  bool _forcedLandscape = false;

  @override
  void initState() {
    super.initState();
    _loadInitialState();
    _exprController.addListener(_onExpressionChanged);
  }

  Future<void> _loadInitialState() async {
    final history = await _storage.loadHistory();
    final useRadians = await _storage.loadUseRadians();
    if (!mounted) return;
    setState(() {
      _history = history;
      _engine.useRadians = useRadians;
    });
  }

  @override
  void dispose() {
    _exprController.removeListener(_onExpressionChanged);
    _exprController.dispose();
    _exprFocusNode.dispose();
    _exprScrollController.dispose();
    super.dispose();
  }

  void _onExpressionChanged() {
    if (_isError) return;
    final text = _exprController.text;
    final preview = _engine.evaluatePreview(text);
    if (preview != _livePreview) {
      setState(() => _livePreview = preview);
    }
  }

  void _scrollExpressionToEndIfNeeded() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_exprScrollController.hasClients) return;
      final sel = _exprController.selection;
      if (sel.isValid && sel.baseOffset == _exprController.text.length) {
        _exprScrollController.animateTo(
          _exprScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _insertToken(String token, {bool continuesFromResult = false}) {
    if (_isError) {
      _clearAll();
    }

    if (_justEvaluated) {
      final prevResult = _evaluatedResult ?? _exprController.text;
      if (continuesFromResult && prevResult.isNotEmpty) {
        _exprController.value = TextEditingValue(
          text: '$prevResult$token',
          selection: TextSelection.collapsed(offset: prevResult.length + token.length),
        );
      } else {
        _exprController.value = TextEditingValue(
          text: token,
          selection: TextSelection.collapsed(offset: token.length),
        );
      }
      setState(() {
        _justEvaluated = false;
        _evaluatedEquation = null;
        _evaluatedResult = null;
      });
      _scrollExpressionToEndIfNeeded();
      return;
    }

    final value = _exprController.value;
    final text = value.text;
    final selection = value.selection;

    final int start = selection.isValid ? selection.start : text.length;
    final int end = selection.isValid ? selection.end : text.length;

    // Prevent double decimal in the same numeric segment.
    if (token == '.') {
      final before = text.substring(0, start);
      final after = text.substring(end);
      final segBefore = before.split(RegExp(r'[+\−×÷^()%!ʸ√]')).last;
      final segAfter = after.split(RegExp(r'[+\−×÷^()%!ʸ√]')).first;
      if (segBefore.contains('.') || segAfter.contains('.')) {
        return;
      }
      if (segBefore.isEmpty) {
        token = '0.';
      }
    }

    // Replace trailing binary operator if another binary operator is pressed.
    const binaryOps = ['+', '−', '×', '÷', '^'];
    if (binaryOps.contains(token) && start == end && start > 0) {
      final prevChar = text[start - 1];
      if (binaryOps.contains(prevChar) && !(token == '−' && prevChar != '−')) {
        final newText = text.replaceRange(start - 1, start, token);
        _exprController.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: start),
        );
        return;
      }
    }

    final newText = text.replaceRange(start, end, token);
    final newOffset = start + token.length;
    _exprController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newOffset),
    );
    _scrollExpressionToEndIfNeeded();
  }

  void _backspace() {
    if (_isError) {
      _clearAll();
      return;
    }
    if (_justEvaluated) {
      setState(() {
        _justEvaluated = false;
        _evaluatedEquation = null;
        _evaluatedResult = null;
      });
    }

    final value = _exprController.value;
    final text = value.text;
    if (text.isEmpty) return;

    final selection = value.selection;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;

    if (start != end) {
      final newText = text.replaceRange(start, end, '');
      _exprController.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(offset: start),
      );
      return;
    }

    if (start <= 0) return;

    // Delete multi-character tokens atomically (e.g. "sin⁻¹(", "sinh(", "log₂(").
    const multiTokens = [
      'sinh⁻¹(',
      'cosh⁻¹(',
      'tanh⁻¹(',
      'sin⁻¹(',
      'cos⁻¹(',
      'tan⁻¹(',
      'sinh(',
      'cosh(',
      'tanh(',
      'log₂(',
      'sin(',
      'cos(',
      'tan(',
      'ln(',
      'lg(',
      '√(',
      '∛(',
      'ʸ√',
      'EE',
    ];
    int deleteCount = 1;
    final before = text.substring(0, start);
    for (final tok in multiTokens) {
      if (before.endsWith(tok)) {
        deleteCount = tok.length;
        break;
      }
    }

    final newStart = start - deleteCount;
    final newText = text.replaceRange(newStart, start, '');
    _exprController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newStart),
    );
  }

  void _clearAll() {
    setState(() {
      _exprController.value = const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
      _livePreview = null;
      _evaluatedEquation = null;
      _evaluatedResult = null;
      _justEvaluated = false;
      _isError = false;
    });
  }

  void _toggleSign() {
    if (_isError) {
      _clearAll();
      return;
    }
    final text = _exprController.text;
    if (text.isEmpty) {
      _insertToken('−');
      return;
    }
    if (_justEvaluated) {
      final current = _evaluatedResult ?? text;
      final toggled = current.startsWith('-')
          ? current.substring(1)
          : (current.startsWith('−') ? current.substring(1) : '−$current');
      _exprController.value = TextEditingValue(
        text: toggled,
        selection: TextSelection.collapsed(offset: toggled.length),
      );
      setState(() {
        _justEvaluated = false;
        _evaluatedEquation = null;
        _evaluatedResult = null;
      });
      return;
    }

    final sel = _exprController.selection;
    final cursor = sel.isValid ? sel.baseOffset : text.length;
    final before = text.substring(0, cursor);
    final match = RegExp(r'(\(−|−|-)?(\d*\.?\d+)$').firstMatch(before);
    if (match != null) {
      final prefix = match.group(1);
      final digits = match.group(2)!;
      if (prefix == '(−') {
        final replaced = text.replaceRange(match.start, match.end, digits);
        _exprController.value = TextEditingValue(
          text: replaced,
          selection: TextSelection.collapsed(offset: cursor - 2),
        );
      } else if (prefix == '−' || prefix == '-') {
        // Check if binary subtraction or unary minus.
        final isUnary = match.start == 0 ||
            RegExp(r'[+\−×÷(^]$').hasMatch(text[match.start - 1]);
        if (isUnary) {
          final replaced = text.replaceRange(match.start, match.end, digits);
          _exprController.value = TextEditingValue(
            text: replaced,
            selection: TextSelection.collapsed(offset: cursor - 1),
          );
        } else {
          final wrapped = '(−$digits';
          final replaced = text.replaceRange(match.start + 1, match.end, wrapped);
          _exprController.value = TextEditingValue(
            text: replaced,
            selection: TextSelection.collapsed(offset: cursor + 2),
          );
        }
      } else {
        final insertion = match.start == 0 ? '−$digits' : '(−$digits';
        final delta = match.start == 0 ? 1 : 2;
        final replaced = text.replaceRange(match.start, match.end, insertion);
        _exprController.value = TextEditingValue(
          text: replaced,
          selection: TextSelection.collapsed(offset: cursor + delta),
        );
      }
    } else {
      _insertToken('−');
    }
  }

  void _evaluate() {
    final expr = _exprController.text.trim();
    if (expr.isEmpty) return;

    try {
      final resultNum = _engine.evaluate(expr);
      final formatted = _engine.formatNumber(resultNum);
      if (formatted == 'Error') {
        throw const FormatException('Error');
      }

      final item = CalculationHistoryItem(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        expression: expr,
        result: formatted,
        timestamp: DateTime.now(),
      );

      final updatedHistory = [item, ..._history].take(100).toList();
      _storage.saveHistory(updatedHistory);

      setState(() {
        _history = updatedHistory;
        _evaluatedEquation = expr;
        _evaluatedResult = formatted;
        _livePreview = formatted;
        _justEvaluated = true;
        _isError = false;
        _exprController.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
      });
    } catch (_) {
      setState(() {
        _isError = true;
        _evaluatedEquation = expr;
        _evaluatedResult = null;
        _livePreview = null;
        _justEvaluated = false;
      });
    }
  }

  double? _currentNumericValue() {
    if (_isError) return null;
    final text = _exprController.text.trim();
    if (text.isEmpty) return null;
    return _engine.tryEvaluate(text);
  }

  void _memoryClear() {
    setState(() => _engine.memoryClear());
  }

  void _memoryAdd() {
    final v = _currentNumericValue();
    if (v != null) {
      setState(() => _engine.memoryAdd(v));
    }
  }

  void _memorySubtract() {
    final v = _currentNumericValue();
    if (v != null) {
      setState(() => _engine.memorySubtract(v));
    }
  }

  void _memoryRecall() {
    final mem = _engine.memoryRecall();
    if (mem == null) return;
    _insertToken(_engine.formatNumber(mem));
  }

  void _toggleAngleMode() {
    setState(() {
      _engine.useRadians = !_engine.useRadians;
      _livePreview = _engine.evaluatePreview(_exprController.text);
    });
    _storage.saveUseRadians(_engine.useRadians);
  }

  Future<void> _switchToLandscape() async {
    HapticFeedback.lightImpact();
    _forcedLandscape = true;
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
  }

  Future<void> _switchToPortrait() async {
    HapticFeedback.lightImpact();
    _forcedLandscape = false;
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    // Release lock briefly after settling so device auto-rotate still works.
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted && widget.isActive && !_forcedLandscape) {
        SystemChrome.setPreferredOrientations(DeviceOrientation.values);
      }
    });
  }

  void _openHistorySheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.68,
              ),
              decoration: const BoxDecoration(
                color: AppColors.background,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'History',
                        style: AppTheme.textStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (_history.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            _storage.clearHistory();
                            setState(() => _history = []);
                            setSheetState(() {});
                          },
                          child: Text(
                            'Clear all',
                            style: AppTheme.textStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.accent,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_history.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 40),
                      child: Column(
                        children: [
                          Icon(
                            Icons.history_rounded,
                            size: 38,
                            color: AppColors.muted.withValues(alpha: 0.55),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No calculations yet',
                            style: AppTheme.textStyle(
                              fontSize: 14.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _history.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = _history[index];
                          return Dismissible(
                            key: ValueKey(item.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 18),
                              decoration: BoxDecoration(
                                color: AppColors.accent.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                color: AppColors.accent,
                              ),
                            ),
                            onDismissed: (_) {
                              final updated = [..._history]..removeAt(index);
                              _storage.saveHistory(updated);
                              setState(() => _history = updated);
                              setSheetState(() {});
                            },
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                _insertToken(item.result);
                                Navigator.of(sheetContext).pop();
                              },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                decoration: AppTheme.cardDecoration(radius: 18),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      item.expression,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.textStyle(
                                        fontSize: 13.5,
                                        color: AppColors.muted,
                                        tabular: true,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      item.result,
                                      style: AppTheme.displayStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return isLandscape ? _buildLandscape() : _buildPortrait();
  }

  Widget _buildPortrait() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        children: [
          // Display workspace
          Expanded(
            flex: 10,
            child: _buildDisplayArea(compact: false),
          ),

          // Toolbar row cleanly ABOVE memory row
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4, right: 4),
            child: Row(
              children: [
                _ToolbarIconButton(
                  icon: Icons.history_rounded,
                  tooltip: 'History',
                  onTap: _openHistorySheet,
                ),
                const SizedBox(width: 6),
                _ToolbarIconButton(
                  icon: Icons.screen_rotation_rounded,
                  tooltip: 'Scientific mode',
                  onTap: _switchToLandscape,
                ),
                const Spacer(),
                if (_engine.hasMemory)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.sand,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'M',
                      style: AppTheme.textStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // 4x6 keypad grid
          Expanded(
            flex: 20,
            child: _buildPortraitKeypad(),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscape() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Column(
        children: [
          // Top compact row: toolbar on left, expression + preview on right
          Expanded(
            flex: 9,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _ToolbarIconButton(
                          icon: Icons.history_rounded,
                          tooltip: 'History',
                          onTap: _openHistorySheet,
                        ),
                        const SizedBox(width: 4),
                        _ToolbarIconButton(
                          icon: Icons.stay_current_portrait_rounded,
                          tooltip: 'Portrait mode',
                          onTap: _switchToPortrait,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildDisplayArea(compact: true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 8x6 Scientific + Standard keypad
          Expanded(
            flex: 22,
            child: _buildLandscapeKeypad(),
          ),
        ],
      ),
    );
  }

  Widget _buildDisplayArea({required bool compact}) {
    final exprLength = _exprController.text.length;
    final double exprFontSize = compact
        ? (exprLength > 24 ? 19 : (exprLength > 15 ? 23 : 28))
        : (exprLength > 18 ? 28 : (exprLength > 11 ? 34 : 42));

    final resultFontSize = compact ? 34.0 : 52.0;

    return SizedBox(
      width: double.infinity,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_justEvaluated && _evaluatedEquation != null) ...[
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  _evaluatedEquation!,
                  maxLines: 1,
                  style: AppTheme.textStyle(
                    fontSize: compact ? 15 : 21,
                    fontWeight: FontWeight.w500,
                    color: AppColors.muted,
                    tabular: true,
                  ),
                ),
              ),
            ),
            SizedBox(height: compact ? 2 : 6),
          ],
          if (_isError) ...[
            if (_evaluatedEquation != null)
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _evaluatedEquation!,
                    maxLines: 1,
                    style: AppTheme.textStyle(
                      fontSize: compact ? 15 : 20,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                      tabular: true,
                    ),
                  ),
                ),
              ),
            SizedBox(height: compact ? 2 : 6),
            Text(
              'Invalid expression',
              style: AppTheme.displayStyle(
                fontSize: compact ? 26 : 34,
                fontWeight: FontWeight.w600,
                color: AppColors.accent,
              ),
            ),
          ] else ...[
            // Editable expression input supporting mid-expression cursor placement
            Theme(
              data: Theme.of(context).copyWith(
                textSelectionTheme: TextSelectionThemeData(
                  cursorColor: AppColors.accent,
                  selectionColor: AppColors.accent.withValues(alpha: 0.16),
                  selectionHandleColor: AppColors.accent,
                ),
              ),
              child: TextField(
                controller: _exprController,
                focusNode: _exprFocusNode,
                scrollController: _exprScrollController,
                readOnly: true,
                showCursor: true,
                enableInteractiveSelection: true,
                textAlign: TextAlign.right,
                maxLines: 1,
                style: AppTheme.displayStyle(
                  fontSize: _justEvaluated ? resultFontSize : exprFontSize,
                  fontWeight:
                      _justEvaluated ? FontWeight.w700 : FontWeight.w600,
                  color: AppColors.primary,
                  letterSpacing: _justEvaluated ? -1.0 : -0.5,
                ),
                decoration: InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  hintText: '0',
                  hintStyle: AppTheme.displayStyle(
                    fontSize: exprFontSize,
                    fontWeight: FontWeight.w500,
                    color: AppColors.placeholder.withValues(alpha: 0.65),
                  ),
                ),
              ),
            ),
            if (!_justEvaluated && _livePreview != null) ...[
              SizedBox(height: compact ? 2 : 8),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    _livePreview!,
                    maxLines: 1,
                    style: AppTheme.displayStyle(
                      fontSize: compact ? 20 : 26,
                      fontWeight: FontWeight.w500,
                      color: AppColors.muted,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ),
            ] else if (!_justEvaluated) ...[
              SizedBox(height: compact ? 2 : 8),
              Opacity(
                opacity: 0,
                child: Text(
                  '0',
                  style: AppTheme.displayStyle(
                    fontSize: compact ? 20 : 26,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
          SizedBox(height: compact ? 2 : 10),
        ],
      ),
    );
  }

  Widget _buildPortraitKeypad() {
    const gap = 10.0;
    return Column(
      children: [
        // Row 1: Memory
        Expanded(
          flex: 7,
          child: Row(
            children: [
              _memKey('mc', _memoryClear),
              const SizedBox(width: gap),
              _memKey('m+', _memoryAdd),
              const SizedBox(width: gap),
              _memKey('m-', _memorySubtract),
              const SizedBox(width: gap),
              _memKey('mr', _memoryRecall, highlightDot: _engine.hasMemory),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 2
        Expanded(
          flex: 10,
          child: Row(
            children: [
              _opKey('AC', _clearAll, textColor: AppColors.accent, fontSize: 22),
              const SizedBox(width: gap),
              _backspaceKey(isLandscape: false),
              const SizedBox(width: gap),
              _opKey('+/-', _toggleSign, fontSize: 22),
              const SizedBox(width: gap),
              _opKey('÷', () => _insertToken('÷', continuesFromResult: true),
                  fontSize: 28),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 3
        Expanded(
          flex: 10,
          child: Row(
            children: [
              _numKey('7'),
              const SizedBox(width: gap),
              _numKey('8'),
              const SizedBox(width: gap),
              _numKey('9'),
              const SizedBox(width: gap),
              _opKey('×', () => _insertToken('×', continuesFromResult: true),
                  fontSize: 26),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 4
        Expanded(
          flex: 10,
          child: Row(
            children: [
              _numKey('4'),
              const SizedBox(width: gap),
              _numKey('5'),
              const SizedBox(width: gap),
              _numKey('6'),
              const SizedBox(width: gap),
              _opKey('−', () => _insertToken('−', continuesFromResult: true),
                  fontSize: 28),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 5
        Expanded(
          flex: 10,
          child: Row(
            children: [
              _numKey('1'),
              const SizedBox(width: gap),
              _numKey('2'),
              const SizedBox(width: gap),
              _numKey('3'),
              const SizedBox(width: gap),
              _opKey('+', () => _insertToken('+', continuesFromResult: true),
                  fontSize: 28),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 6
        Expanded(
          flex: 10,
          child: Row(
            children: [
              _numKey('%', continuesFromResult: true),
              const SizedBox(width: gap),
              _numKey('0'),
              const SizedBox(width: gap),
              _numKey('.'),
              const SizedBox(width: gap),
              _equalsKey(isLandscape: false),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLandscapeKeypad() {
    const gap = 7.0;
    final s = _isSecondMode;

    return Column(
      children: [
        // Row 1
        Expanded(
          child: Row(
            children: [
              _sciKey(
                '2nd',
                () => setState(() => _isSecondMode = !_isSecondMode),
                active: s,
              ),
              const SizedBox(width: gap),
              _sciKey('(', () => _insertToken('(')),
              const SizedBox(width: gap),
              _sciKey(')', () => _insertToken(')')),
              const SizedBox(width: gap),
              _sciKey(
                s ? '2ˣ' : '10ˣ',
                () => _insertToken(s ? '2^(' : '10^('),
              ),
              const SizedBox(width: gap),
              _memKey('mc', _memoryClear, compact: true),
              const SizedBox(width: gap),
              _memKey('m+', _memoryAdd, compact: true),
              const SizedBox(width: gap),
              _memKey('m-', _memorySubtract, compact: true),
              const SizedBox(width: gap),
              _memKey('mr', _memoryRecall,
                  compact: true, highlightDot: _engine.hasMemory),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 2
        Expanded(
          child: Row(
            children: [
              _sciKey('1/x', () => _insertToken('1÷(')),
              const SizedBox(width: gap),
              _sciKey('x²', () => _insertToken('²', continuesFromResult: true)),
              const SizedBox(width: gap),
              _sciKey('x³', () => _insertToken('³', continuesFromResult: true)),
              const SizedBox(width: gap),
              _sciKey('xʸ', () => _insertToken('^', continuesFromResult: true)),
              const SizedBox(width: gap),
              _opKey('AC', _clearAll,
                  textColor: AppColors.accent, fontSize: 15, compact: true),
              const SizedBox(width: gap),
              _backspaceKey(isLandscape: true),
              const SizedBox(width: gap),
              _opKey('+/-', _toggleSign, fontSize: 15, compact: true),
              const SizedBox(width: gap),
              _opKey('÷', () => _insertToken('÷', continuesFromResult: true),
                  fontSize: 20, compact: true),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 3
        Expanded(
          child: Row(
            children: [
              _sciKey('x!', () => _insertToken('!', continuesFromResult: true)),
              const SizedBox(width: gap),
              _sciKey(s ? '∛' : '√', () => _insertToken(s ? '∛(' : '√(')),
              const SizedBox(width: gap),
              _sciKey(
                  'ʸ√x', () => _insertToken('ʸ√', continuesFromResult: true)),
              const SizedBox(width: gap),
              _sciKey(
                s ? 'log₂' : 'lg',
                () => _insertToken(s ? 'log₂(' : 'lg('),
              ),
              const SizedBox(width: gap),
              _numKey('7', compact: true),
              const SizedBox(width: gap),
              _numKey('8', compact: true),
              const SizedBox(width: gap),
              _numKey('9', compact: true),
              const SizedBox(width: gap),
              _opKey('×', () => _insertToken('×', continuesFromResult: true),
                  fontSize: 19, compact: true),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 4
        Expanded(
          child: Row(
            children: [
              _sciKey(
                s ? 'sin⁻¹' : 'sin',
                () => _insertToken(s ? 'sin⁻¹(' : 'sin('),
              ),
              const SizedBox(width: gap),
              _sciKey(
                s ? 'cos⁻¹' : 'cos',
                () => _insertToken(s ? 'cos⁻¹(' : 'cos('),
              ),
              const SizedBox(width: gap),
              _sciKey(
                s ? 'tan⁻¹' : 'tan',
                () => _insertToken(s ? 'tan⁻¹(' : 'tan('),
              ),
              const SizedBox(width: gap),
              _sciKey(s ? 'e' : 'ln', () => _insertToken(s ? 'e' : 'ln(')),
              const SizedBox(width: gap),
              _numKey('4', compact: true),
              const SizedBox(width: gap),
              _numKey('5', compact: true),
              const SizedBox(width: gap),
              _numKey('6', compact: true),
              const SizedBox(width: gap),
              _opKey('−', () => _insertToken('−', continuesFromResult: true),
                  fontSize: 20, compact: true),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 5
        Expanded(
          child: Row(
            children: [
              _sciKey(
                s ? 'sinh⁻¹' : 'sinh',
                () => _insertToken(s ? 'sinh⁻¹(' : 'sinh('),
              ),
              const SizedBox(width: gap),
              _sciKey(
                s ? 'cosh⁻¹' : 'cosh',
                () => _insertToken(s ? 'cosh⁻¹(' : 'cosh('),
              ),
              const SizedBox(width: gap),
              _sciKey(
                s ? 'tanh⁻¹' : 'tanh',
                () => _insertToken(s ? 'tanh⁻¹(' : 'tanh('),
              ),
              const SizedBox(width: gap),
              _sciKey('eˣ', () => _insertToken('e^(')),
              const SizedBox(width: gap),
              _numKey('1', compact: true),
              const SizedBox(width: gap),
              _numKey('2', compact: true),
              const SizedBox(width: gap),
              _numKey('3', compact: true),
              const SizedBox(width: gap),
              _opKey('+', () => _insertToken('+', continuesFromResult: true),
                  fontSize: 20, compact: true),
            ],
          ),
        ),
        const SizedBox(height: gap),
        // Row 6
        Expanded(
          child: Row(
            children: [
              _sciKey(
                _engine.useRadians ? 'Rad' : 'Deg',
                _toggleAngleMode,
                active: _engine.useRadians,
              ),
              const SizedBox(width: gap),
              _sciKey('π', () => _insertToken('π')),
              const SizedBox(width: gap),
              _sciKey('EE', () => _insertToken('EE', continuesFromResult: true)),
              const SizedBox(width: gap),
              _sciKey('Rand', () => _insertToken(_engine.randomValue())),
              const SizedBox(width: gap),
              _numKey('%', compact: true, continuesFromResult: true),
              const SizedBox(width: gap),
              _numKey('0', compact: true),
              const SizedBox(width: gap),
              _numKey('.', compact: true),
              const SizedBox(width: gap),
              _equalsKey(isLandscape: true),
            ],
          ),
        ),
      ],
    );
  }

  Widget _memKey(
    String label,
    VoidCallback onTap, {
    bool compact = false,
    bool highlightDot = false,
  }) {
    return Expanded(
      child: TactileKey(
        onTap: onTap,
        backgroundColor: AppColors.surface,
        hapticType: KeyHapticType.light,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: AppTheme.textStyle(
                fontSize: compact ? 13 : 15,
                fontWeight: FontWeight.w500,
                color: AppColors.primary,
              ),
            ),
            if (highlightDot) ...[
              const SizedBox(width: 4),
              Container(
                width: 5,
                height: 5,
                decoration: const BoxDecoration(
                  color: AppColors.accent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _numKey(
    String label, {
    bool compact = false,
    bool continuesFromResult = false,
  }) {
    return Expanded(
      child: TactileKey(
        onTap: () => _insertToken(label, continuesFromResult: continuesFromResult),
        backgroundColor: AppColors.surface,
        hapticType: KeyHapticType.light,
        child: Text(
          label,
          style: AppTheme.textStyle(
            fontSize: compact ? 16 : 26,
            fontWeight: FontWeight.w500,
            color: AppColors.primary,
            tabular: true,
          ),
        ),
      ),
    );
  }

  Widget _opKey(
    String label,
    VoidCallback onTap, {
    Color textColor = AppColors.primary,
    double fontSize = 24,
    bool compact = false,
  }) {
    return Expanded(
      child: TactileKey(
        onTap: onTap,
        backgroundColor: AppColors.sand,
        pressedColor: AppColors.sandPressed,
        elevated: false,
        hapticType: KeyHapticType.medium,
        child: Text(
          label,
          style: AppTheme.textStyle(
            fontSize: compact ? fontSize : fontSize,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }

  Widget _sciKey(
    String label,
    VoidCallback onTap, {
    bool active = false,
  }) {
    return Expanded(
      child: TactileKey(
        onTap: onTap,
        backgroundColor: active ? AppColors.accentSoft : AppColors.surface,
        border: active
            ? Border.all(
                color: AppColors.accent.withValues(alpha: 0.45),
                width: 1,
              )
            : null,
        hapticType: KeyHapticType.medium,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              style: AppTheme.textStyle(
                fontSize: 13.5,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? AppColors.accent : AppColors.primary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _backspaceKey({required bool isLandscape}) {
    return Expanded(
      child: TactileKey(
        onTap: _backspace,
        onLongPress: _clearAll,
        backgroundColor: AppColors.sand,
        pressedColor: AppColors.sandPressed,
        elevated: false,
        hapticType: KeyHapticType.medium,
        child: Icon(
          Icons.backspace_outlined,
          size: isLandscape ? 17 : 23,
          color: AppColors.accent,
        ),
      ),
    );
  }

  Widget _equalsKey({required bool isLandscape}) {
    return Expanded(
      child: TactileKey(
        onTap: _evaluate,
        backgroundColor: AppColors.accent,
        pressedColor: const Color(0xFFC24E20),
        elevated: false,
        hapticType: KeyHapticType.medium,
        child: Text(
          '=',
          style: AppTheme.textStyle(
            fontSize: isLandscape ? 22 : 30,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _ToolbarIconButton extends StatefulWidget {
  const _ToolbarIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_ToolbarIconButton> createState() => _ToolbarIconButtonState();
}

class _ToolbarIconButtonState extends State<_ToolbarIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.9 : 1.0,
          duration: const Duration(milliseconds: 80),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: _pressed ? AppColors.sand : Colors.transparent,
              shape: BoxShape.circle,
            ),
            child: Icon(
              widget.icon,
              size: 21,
              color: AppColors.primary.withValues(alpha: 0.85),
            ),
          ),
        ),
      ),
    );
  }
}
