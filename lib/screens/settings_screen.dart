import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/ai_math_service.dart';
import '../services/api_key_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_key.dart';

enum _KeyStatus {
  none,
  savedUntested,
  working,
  notWorking,
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

/// Custom controller that always renders dots while keeping `obscureText: false`
/// so Android/OEM Secure Keyboards do not block clipboard press-and-hold paste.
class _MaskedKeyController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    return TextSpan(
      style: style,
      text: '•' * text.length,
    );
  }
}

class _SettingsScreenState extends State<SettingsScreen> {
  final ApiKeyService _apiKeyService = const ApiKeyService();
  final AiMathService _aiMathService = AiMathService();
  final _MaskedKeyController _controller = _MaskedKeyController();
  final FocusNode _focusNode = FocusNode();

  static const String _maskedPlaceholder = '••••••••••••••••••••••••';

  bool _hasSavedKey = false;
  bool _isLocked = false;
  bool _isTesting = false;
  bool _isSaving = false;
  _KeyStatus _status = _KeyStatus.none;

  @override
  void initState() {
    super.initState();
    _loadKeyPresence();
  }

  Future<void> _loadKeyPresence() async {
    final hasKey = await _apiKeyService.hasSavedKey();
    if (!mounted) return;
    setState(() {
      _hasSavedKey = hasKey;
      _isLocked = hasKey;
      _status = hasKey ? _KeyStatus.savedUntested : _KeyStatus.none;
      if (hasKey) {
        // Never load the actual saved key back into the TextEditingController.
        _controller.text = _maskedPlaceholder;
      } else {
        _controller.clear();
      }
    });
  }

  @override
  void dispose() {
    // Scrub raw input from controller memory on exit.
    _controller.clear();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    if (_isLocked || _isSaving) return;
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      HapticFeedback.lightImpact();
      return;
    }

    setState(() => _isSaving = true);
    try {
      await _apiKeyService.saveKey(raw);
      // Immediately clear raw text from memory and lock field with fixed dots.
      _controller.clear();
      _focusNode.unfocus();
      if (!mounted) return;
      setState(() {
        _hasSavedKey = true;
        _isLocked = true;
        _controller.text = _maskedPlaceholder;
        _status = _KeyStatus.savedUntested;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _handleEdit() {
    HapticFeedback.lightImpact();
    _controller.clear();
    setState(() {
      _isLocked = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  Future<void> _handleDelete() async {
    HapticFeedback.mediumImpact();
    await _apiKeyService.deleteKey();
    _controller.clear();
    _focusNode.unfocus();
    if (!mounted) return;
    setState(() {
      _hasSavedKey = false;
      _isLocked = false;
      _status = _KeyStatus.none;
    });
  }

  Future<void> _handleTestKey() async {
    if (_isTesting) return;
    HapticFeedback.lightImpact();

    final candidate =
        !_isLocked && _controller.text.trim().isNotEmpty
            ? _controller.text.trim()
            : null;

    if (candidate == null && !_hasSavedKey) {
      setState(() => _status = _KeyStatus.none);
      return;
    }

    setState(() => _isTesting = true);
    final ok = await _aiMathService.testApiKey(candidateKey: candidate);
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _status = ok ? _KeyStatus.working : _KeyStatus.notWorking;
    });
  }

  String get _statusText {
    switch (_status) {
      case _KeyStatus.working:
        return 'Key is working';
      case _KeyStatus.notWorking:
        return 'Key is not working';
      case _KeyStatus.savedUntested:
        return 'Key saved — tap Test Key to check';
      case _KeyStatus.none:
        return 'No key saved';
    }
  }

  Color get _statusDotColor {
    switch (_status) {
      case _KeyStatus.working:
        return AppColors.success;
      case _KeyStatus.notWorking:
        return AppColors.accent;
      case _KeyStatus.savedUntested:
      case _KeyStatus.none:
        return AppColors.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemUiOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Stack(
            children: [
              // Only back arrow at top-left
              Positioned(
                top: 12,
                left: 16,
                child: IconButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    Navigator.of(context).pop();
                  },
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: AppColors.primary,
                    size: 24,
                  ),
                  tooltip: 'Back',
                ),
              ),

              // Centered single Gemini API key block — nothing else on this page
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 26),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 1. Live Key Status Indicator
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: _statusDotColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _statusText,
                                  style: AppTheme.textStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: _status == _KeyStatus.working
                                        ? AppColors.success
                                        : (_status == _KeyStatus.notWorking
                                            ? AppColors.accent
                                            : AppColors.muted),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // 2. Strictly non-viewable rectangular horizontal input box
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: AppColors.border,
                              width: 1.1,
                            ),
                            boxShadow: AppTheme.softShadow(blur: 14, offsetY: 4),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          child: TextField(
                            controller: _controller,
                            focusNode: _focusNode,
                            readOnly: _isLocked,
                            // Avoid obscureText so OEM Secure Keyboards allow paste;
                            // _MaskedKeyController renders dots instead.
                            obscureText: false,
                            keyboardType: TextInputType.text,
                            enableSuggestions: false,
                            autocorrect: false,
                            enableInteractiveSelection: !_isLocked,
                            // Allow only Paste & Select All when unlocked; block Copy/Cut
                            contextMenuBuilder: (context, editableTextState) {
                              if (_isLocked) return const SizedBox.shrink();
                              final allowed = editableTextState
                                  .contextMenuButtonItems
                                  .where(
                                    (item) =>
                                        item.type ==
                                            ContextMenuButtonType.paste ||
                                        item.type ==
                                            ContextMenuButtonType.selectAll,
                                  )
                                  .toList();
                              if (allowed.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return AdaptiveTextSelectionToolbar.buttonItems(
                                anchors: editableTextState.contextMenuAnchors,
                                buttonItems: allowed,
                              );
                            },
                            style: AppTheme.textStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: AppColors.primary,
                              letterSpacing: 1.8,
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: 'Enter your Gemini API key here',
                              hintStyle: AppTheme.textStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w500,
                                color: AppColors.placeholder,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // 3. Action buttons cleanly arranged below the box
                        Row(
                          children: [
                            Expanded(
                              child: _SettingsActionButton(
                                label: 'Save',
                                onTap: _isLocked ? null : _handleSave,
                                primary: !_isLocked,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SettingsActionButton(
                                label: 'Edit',
                                onTap: _hasSavedKey || _controller.text.isNotEmpty
                                    ? _handleEdit
                                    : null,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _SettingsActionButton(
                                label: 'Delete',
                                onTap: _hasSavedKey ? _handleDelete : null,
                                destructive: true,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TactileKey(
                          onTap: _isTesting ? () {} : _handleTestKey,
                          backgroundColor: AppColors.surface,
                          borderRadius: 14,
                          border: Border.all(
                            color: AppColors.border,
                            width: 1,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          hapticType: KeyHapticType.medium,
                          child: _isTesting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: AppColors.accent,
                                  ),
                                )
                              : Text(
                                  'Test Key',
                                  style: AppTheme.textStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primary,
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SettingsActionButton extends StatelessWidget {
  const _SettingsActionButton({
    required this.label,
    required this.onTap,
    this.primary = false,
    this.destructive = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final Color bgColor;
    final Color textColor;

    if (primary) {
      bgColor = enabled ? AppColors.accent : AppColors.sand;
      textColor = enabled ? Colors.white : AppColors.muted;
    } else if (destructive) {
      bgColor = enabled ? AppColors.sand : AppColors.sand.withValues(alpha: 0.55);
      textColor = enabled ? AppColors.accent : AppColors.muted.withValues(alpha: 0.6);
    } else {
      bgColor = enabled ? AppColors.surface : AppColors.sand.withValues(alpha: 0.55);
      textColor = enabled ? AppColors.primary : AppColors.muted.withValues(alpha: 0.6);
    }

    return Opacity(
      opacity: enabled ? 1.0 : 0.72,
      child: TactileKey(
        onTap: onTap ?? () {},
        backgroundColor: bgColor,
        borderRadius: 14,
        elevated: !primary && !destructive && enabled,
        padding: const EdgeInsets.symmetric(vertical: 12),
        hapticType: KeyHapticType.medium,
        child: Text(
          label,
          style: AppTheme.textStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
    );
  }
}
