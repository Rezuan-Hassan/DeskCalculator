import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:permission_handler/permission_handler.dart';
import '../services/ai_math_service.dart';
import '../services/api_key_service.dart';
import '../theme/app_theme.dart';
import '../widgets/tactile_key.dart';
import 'settings_screen.dart';

class _CropRequest {
  const _CropRequest({
    required this.rawBytes,
    required this.targetAspectRatio,
  });

  final Uint8List rawBytes;
  final double targetAspectRatio;
}

/// Top-level isolate worker: bakes EXIF orientation, crops strictly to the
/// centered viewfinder aspect ratio (matching BoxFit.cover preview), resizes to
/// max 1024px wide, and compresses to JPEG (~80% quality).
Uint8List _cropAndCompressIsolate(_CropRequest req) {
  final decoded = img.decodeImage(req.rawBytes);
  if (decoded == null) {
    throw const FormatException('Unable to decode captured image.');
  }

  final oriented = img.bakeOrientation(decoded);
  final imgW = oriented.width;
  final imgH = oriented.height;
  final imgRatio = imgW / imgH;
  final viewRatio = req.targetAspectRatio;

  int cropW;
  int cropH;
  if (imgRatio > viewRatio) {
    cropH = imgH;
    cropW = (imgH * viewRatio).round().clamp(1, imgW);
  } else {
    cropW = imgW;
    cropH = (imgW / viewRatio).round().clamp(1, imgH);
  }

  final x = ((imgW - cropW) / 2).round();
  final y = ((imgH - cropH) / 2).round();

  img.Image cropped = img.copyCrop(
    oriented,
    x: x,
    y: y,
    width: cropW,
    height: cropH,
  );

  if (cropped.width > 1024) {
    cropped = img.copyResize(
      cropped,
      width: 1024,
      interpolation: img.Interpolation.average,
    );
  }

  return Uint8List.fromList(img.encodeJpg(cropped, quality: 80));
}

class MathCameraScreen extends StatefulWidget {
  const MathCameraScreen({super.key});

  @override
  State<MathCameraScreen> createState() => _MathCameraScreenState();
}

class _MathCameraScreenState extends State<MathCameraScreen>
    with WidgetsBindingObserver {
  static const double _viewfinderAspect = 1.6;

  final ApiKeyService _apiKeyService = const ApiKeyService();
  final AiMathService _aiMathService = AiMathService();

  CameraController? _controller;
  bool _cameraReady = false;
  bool _permissionDenied = false;
  bool _permanentlyDenied = false;
  bool _flashOn = false;
  bool _capturing = false;
  bool _solving = false;
  bool _loadingSteps = false;
  bool _missingApiKey = false;
  bool _copied = false;

  Uint8List? _croppedBytes;
  String? _answer;
  String? _steps;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (state == AppLifecycleState.inactive) {
      controller.dispose();
      _controller = null;
      _cameraReady = false;
    } else if (state == AppLifecycleState.resumed && _croppedBytes == null) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    final status = await Permission.camera.request();
    if (!mounted) return;

    if (!status.isGranted) {
      setState(() {
        _permissionDenied = true;
        _permanentlyDenied = status.isPermanentlyDenied;
        _cameraReady = false;
      });
      return;
    }

    setState(() {
      _permissionDenied = false;
      _permanentlyDenied = false;
    });

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (!mounted) return;
        setState(() {
          _errorMessage = 'No camera available on this device.';
          _cameraReady = false;
        });
        return;
      }

      final rear = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final prev = _controller;
      if (prev != null) {
        await prev.dispose();
      }

      final controller = CameraController(
        rear,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      await controller.setFlashMode(FlashMode.off);

      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _cameraReady = true;
        _flashOn = false;
        _errorMessage = null;
      });
    } on CameraException catch (e) {
      if (!mounted) return;
      if (e.code.contains('AccessDenied')) {
        setState(() {
          _permissionDenied = true;
          _cameraReady = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Unable to start camera.';
          _cameraReady = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to start camera.';
        _cameraReady = false;
      });
    }
  }

  Future<void> _toggleFlash() async {
    final controller = _controller;
    if (controller == null || !_cameraReady) return;
    HapticFeedback.lightImpact();
    final next = !_flashOn;
    try {
      await controller.setFlashMode(next ? FlashMode.torch : FlashMode.off);
      if (mounted) setState(() => _flashOn = next);
    } catch (_) {
      // Device may not support torch mode.
    }
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null || !_cameraReady || _capturing) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _capturing = true;
      _errorMessage = null;
      _answer = null;
      _steps = null;
      _missingApiKey = false;
      _copied = false;
    });

    try {
      final file = await controller.takePicture();
      if (_flashOn) {
        try {
          await controller.setFlashMode(FlashMode.off);
        } catch (_) {}
      }
      final rawBytes = await File(file.path).readAsBytes();
      try {
        await File(file.path).delete();
      } catch (_) {}

      final cropped = await compute(
        _cropAndCompressIsolate,
        _CropRequest(
          rawBytes: rawBytes,
          targetAspectRatio: _viewfinderAspect,
        ),
      );

      if (!mounted) return;
      setState(() {
        _croppedBytes = cropped;
        _flashOn = false;
        _capturing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _capturing = false;
        _errorMessage = 'Could not capture photo. Please retry.';
      });
    }
  }

  void _retake() {
    HapticFeedback.lightImpact();
    setState(() {
      _croppedBytes = null;
      _answer = null;
      _steps = null;
      _errorMessage = null;
      _missingApiKey = false;
      _solving = false;
      _loadingSteps = false;
      _copied = false;
    });
    if (_controller == null || !_controller!.value.isInitialized) {
      _initCamera();
    }
  }

  Future<void> _solveCapturedImage() async {
    final bytes = _croppedBytes;
    if (bytes == null || _solving) return;

    HapticFeedback.mediumImpact();
    final hasKey = await _apiKeyService.hasSavedKey();
    if (!hasKey) {
      if (!mounted) return;
      setState(() {
        _missingApiKey = true;
        _errorMessage = null;
      });
      return;
    }

    setState(() {
      _solving = true;
      _missingApiKey = false;
      _errorMessage = null;
      _answer = null;
      _steps = null;
      _copied = false;
    });

    try {
      final answer = await _aiMathService.solveImage(bytes);
      if (!mounted) return;
      setState(() {
        _answer = answer;
        _solving = false;
      });
    } on MissingApiKeyException {
      if (!mounted) return;
      setState(() {
        _missingApiKey = true;
        _solving = false;
      });
    } on AiMathException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _solving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Could not solve right now. Please retry.';
        _solving = false;
      });
    }
  }

  Future<void> _requestSteps() async {
    final bytes = _croppedBytes;
    final answer = _answer;
    if (bytes == null || answer == null || _loadingSteps) return;

    HapticFeedback.lightImpact();
    setState(() => _loadingSteps = true);
    try {
      final steps = await _aiMathService.explainSteps(bytes, answer);
      if (!mounted) return;
      setState(() {
        _steps = steps;
        _loadingSteps = false;
      });
    } on AiMathException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _loadingSteps = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingSteps = false);
    }
  }

  Future<void> _copyAnswer() async {
    final ans = _answer;
    if (ans == null || ans.isEmpty) return;
    HapticFeedback.lightImpact();
    await Clipboard.setData(ClipboardData(text: ans));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    if (!mounted) return;
    final hasKey = await _apiKeyService.hasSavedKey();
    if (hasKey && _missingApiKey) {
      setState(() => _missingApiKey = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppTheme.systemUiOverlayStyle,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            children: [
              // Ultra-minimal top bar: back arrow top-left & flash toggle top-right ONLY
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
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
                    IconButton(
                      onPressed: _croppedBytes == null ? _toggleFlash : null,
                      icon: Icon(
                        _flashOn
                            ? Icons.flash_on_rounded
                            : Icons.flash_off_rounded,
                        color: _croppedBytes == null
                            ? (_flashOn ? AppColors.accent : AppColors.primary)
                            : AppColors.muted.withValues(alpha: 0.35),
                        size: 22,
                      ),
                      tooltip: 'Flash',
                    ),
                  ],
                ),
              ),

              // Main centered viewfinder + optional result card
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(height: 28),
                      _buildViewfinder(),
                      const SizedBox(height: 22),
                      if (_missingApiKey) _buildMissingKeyCard(),
                      if (_solving) _buildLoadingCard(),
                      if (_answer != null && !_solving) _buildAnswerCard(),
                      if (_errorMessage != null && !_solving && !_missingApiKey)
                        _buildErrorCard(_errorMessage!),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),

              // Bottom capture / confirm controls
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
                child: _buildControls(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildViewfinder() {
    return AspectRatio(
      aspectRatio: _viewfinderAspect,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Container(
            decoration: BoxDecoration(
              color: AppColors.sand,
              borderRadius: BorderRadius.circular(22),
              boxShadow: AppTheme.softShadow(blur: 18, offsetY: 6),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: _buildViewfinderContent(),
            ),
          ),
          // Subtle rounded corner brackets
          const IgnorePointer(
            child: CustomPaint(
              painter: _CornerBracketsPainter(
                color: AppColors.surface,
                accentColor: AppColors.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewfinderContent() {
    if (_croppedBytes != null) {
      return Image.memory(
        _croppedBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
      );
    }

    if (_permissionDenied) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                color: AppColors.muted,
                size: 30,
              ),
              const SizedBox(height: 8),
              Text(
                'Camera access is required',
                textAlign: TextAlign.center,
                style: AppTheme.textStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _permanentlyDenied ? openAppSettings : _initCamera,
                child: Text(
                  _permanentlyDenied ? 'Open Settings' : 'Allow Camera',
                  style: AppTheme.textStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (!_cameraReady || _controller == null) {
      return const Center(
        child: CircularProgressIndicator(
          color: AppColors.accent,
          strokeWidth: 2.2,
        ),
      );
    }

    final controller = _controller!;
    final previewSize = controller.value.previewSize;
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(
        width: previewSize != null ? previewSize.height : 1000,
        height: previewSize != null ? previewSize.width : 1000,
        child: CameraPreview(controller),
      ),
    );
  }

  Widget _buildControls() {
    if (_croppedBytes == null) {
      // Single centered circular burnt-orange Take Photo shutter button
      return Center(
        child: TactileKey(
          onTap: _capturing || !_cameraReady ? () {} : _capturePhoto,
          backgroundColor: Colors.transparent,
          elevated: false,
          hapticType: KeyHapticType.medium,
          child: Container(
            width: 74,
            height: 74,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.accent, width: 3),
            ),
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.accent,
                shape: BoxShape.circle,
              ),
              child: _capturing
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      );
    }

    // After capture: left X (retake) and right checkmark (send to Gemini)
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 60,
          height: 60,
          child: TactileKey(
            onTap: _retake,
            backgroundColor: AppColors.surface,
            border: Border.all(
              color: AppColors.accent.withValues(alpha: 0.35),
              width: 1.5,
            ),
            hapticType: KeyHapticType.light,
            child: const Icon(
              Icons.close_rounded,
              color: AppColors.accent,
              size: 26,
            ),
          ),
        ),
        const SizedBox(width: 48),
        SizedBox(
          width: 60,
          height: 60,
          child: TactileKey(
            onTap: _solving ? () {} : _solveCapturedImage,
            backgroundColor: AppColors.accent,
            pressedColor: const Color(0xFFC24E20),
            elevated: false,
            hapticType: KeyHapticType.medium,
            child: _solving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2.4,
                    ),
                  )
                : const Icon(
                    Icons.check_rounded,
                    color: Colors.white,
                    size: 28,
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildMissingKeyCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: AppTheme.cardDecoration(radius: 20),
      child: Column(
        children: [
          Text(
            'Add a Gemini API key in Settings to scan math.',
            textAlign: TextAlign.center,
            style: AppTheme.textStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
          TactileKey(
            onTap: _openSettings,
            backgroundColor: AppColors.accent,
            borderRadius: 999,
            elevated: false,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            child: Text(
              'Open Settings',
              style: AppTheme.textStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
      decoration: AppTheme.cardDecoration(radius: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Solving...',
            style: AppTheme.textStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: AppColors.accent.withValues(alpha: 0.3),
        ),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: AppTheme.textStyle(
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
          color: AppColors.accent,
        ),
      ),
    );
  }

  Widget _buildAnswerCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: AppTheme.cardDecoration(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Answer',
                style: AppTheme.textStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.muted,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _copyAnswer,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.sand,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _copied ? Icons.check_rounded : Icons.copy_rounded,
                        size: 14,
                        color: _copied ? AppColors.success : AppColors.primary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        _copied ? 'Copied' : 'Copy',
                        style: AppTheme.textStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _copied ? AppColors.success : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            _answer!,
            style: AppTheme.displayStyle(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
              letterSpacing: -0.3,
              height: 1.25,
            ),
          ),
          if (_steps != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: AppColors.border.withValues(alpha: 0.8)),
            const SizedBox(height: 10),
            SelectableText(
              _steps!,
              style: AppTheme.textStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: AppColors.primary.withValues(alpha: 0.9),
                height: 1.45,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _loadingSteps ? null : _requestSteps,
                child: _loadingSteps
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.accent,
                        ),
                      )
                    : Text(
                        'Show steps',
                        style: AppTheme.textStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accent,
                        ),
                      ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CornerBracketsPainter extends CustomPainter {
  const _CornerBracketsPainter({
    required this.color,
    required this.accentColor,
  });

  final Color color;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 12.0;
    const len = 22.0;
    const r = 10.0;

    final paint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = 3.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()
      // Top-left
      ..moveTo(pad, pad + len)
      ..lineTo(pad, pad + r)
      ..quadraticBezierTo(pad, pad, pad + r, pad)
      ..lineTo(pad + len, pad)
      // Top-right
      ..moveTo(size.width - pad - len, pad)
      ..lineTo(size.width - pad - r, pad)
      ..quadraticBezierTo(size.width - pad, pad, size.width - pad, pad + r)
      ..lineTo(size.width - pad, pad + len)
      // Bottom-left
      ..moveTo(pad, size.height - pad - len)
      ..lineTo(pad, size.height - pad - r)
      ..quadraticBezierTo(pad, size.height - pad, pad + r, size.height - pad)
      ..lineTo(pad + len, size.height - pad)
      // Bottom-right
      ..moveTo(size.width - pad - len, size.height - pad)
      ..lineTo(size.width - pad - r, size.height - pad)
      ..quadraticBezierTo(
          size.width - pad, size.height - pad, size.width - pad, size.height - pad - r)
      ..lineTo(size.width - pad, size.height - pad - len);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CornerBracketsPainter oldDelegate) => false;
}
