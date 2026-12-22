import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'calculator_screen.dart';
import 'cgpa_screen.dart';
import 'math_camera_screen.dart';
import 'settings_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedIndex = 0;

  void _openCamera() {
    HapticFeedback.lightImpact();
    _restorePortraitIfNeeded(() {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const MathCameraScreen()),
      );
    });
  }

  void _openSettings() {
    HapticFeedback.lightImpact();
    _restorePortraitIfNeeded(() {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsScreen()),
      );
    });
  }

  void _selectTab(int index) {
    if (_selectedIndex == index) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedIndex = index);
    if (index == 1) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    } else {
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  Future<void> _restorePortraitIfNeeded(VoidCallback action) async {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
    ]);
    if (!mounted) return;
    action();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;
    final showTopBar = !(isLandscape && _selectedIndex == 0);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemUiOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              if (showTopBar)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
                  child: _SharedTopBar(
                    selectedIndex: _selectedIndex,
                    onSelectTab: _selectTab,
                    onCameraTap: _openCamera,
                    onSettingsTap: _openSettings,
                  ),
                ),
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: [
                    CalculatorScreen(isActive: _selectedIndex == 0),
                    const CgpaScreen(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SharedTopBar extends StatelessWidget {
  const _SharedTopBar({
    required this.selectedIndex,
    required this.onSelectTab,
    required this.onCameraTap,
    required this.onSettingsTap,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelectTab;
  final VoidCallback onCameraTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _CircleIconButton(
            icon: Icons.photo_camera_outlined,
            tooltip: 'Scan math',
            onTap: onCameraTap,
          ),
          _SegmentedPillToggle(
            selectedIndex: selectedIndex,
            onChanged: onSelectTab,
          ),
          _CircleIconButton(
            icon: Icons.settings_outlined,
            tooltip: 'Settings',
            onTap: onSettingsTap,
          ),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatefulWidget {
  const _CircleIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_CircleIconButton> createState() => _CircleIconButtonState();
}

class _CircleIconButtonState extends State<_CircleIconButton> {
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
          scale: _pressed ? 0.92 : 1.0,
          duration: const Duration(milliseconds: 80),
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.border.withValues(alpha: 0.55),
                width: 0.9,
              ),
              boxShadow: AppTheme.softShadow(blur: 12, offsetY: 3),
            ),
            child: Icon(
              widget.icon,
              size: 21,
              color: AppColors.primary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SegmentedPillToggle extends StatelessWidget {
  const _SegmentedPillToggle({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 210,
      height: 42,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.sand,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppColors.border.withValues(alpha: 0.5),
          width: 0.8,
        ),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment:
                selectedIndex == 0 ? Alignment.centerLeft : Alignment.centerRight,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1.0,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.accent.withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(0),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: AppTheme.textStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selectedIndex == 0
                            ? Colors.white
                            : AppColors.primary.withValues(alpha: 0.78),
                      ),
                      child: const Text('Calculate'),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(1),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 180),
                      style: AppTheme.textStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selectedIndex == 1
                            ? Colors.white
                            : AppColors.primary.withValues(alpha: 0.78),
                      ),
                      child: const Text('CGPA'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
