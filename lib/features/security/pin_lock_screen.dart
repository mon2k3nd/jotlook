import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/jotlook_components.dart';
import '../../core/design_system/jotlook_tokens.dart';
import '../../core/theme/jotlook_theme.dart';
import '../../core/widgets/jotlook_widgets.dart';
import '../../services/security_service.dart';

/// Supports 6-digit PIN (default for new setup) AND preserves seamless unlock
/// for legacy 4-digit PINs (auto-upgrading their hash to PBKDF2-HMAC-SHA256
/// upon verification without losing user data — Section 05.2 & T02).
class PinLockScreen extends StatefulWidget {
  const PinLockScreen({
    super.key,
    required this.isSetup,
    required this.biometricEnabled,
    required this.isVi,
    required this.onSuccess,
    this.onCancel,
  });

  final bool isSetup;
  final bool biometricEnabled;
  final bool isVi;
  final ValueChanged<String> onSuccess;
  final VoidCallback? onCancel;

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen>
    with SingleTickerProviderStateMixin {
  int _pinLength = 6;
  String _pin = '';
  String? _firstSetupPin;
  String? _errorMessage;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;
  late final AnimationController _shakeController;
  bool _verifying = false;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    );
    _initCredentialMeta();
    if (!widget.isSetup && widget.biometricEnabled) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
    }
  }

  Future<void> _initCredentialMeta() async {
    if (!widget.isSetup) {
      final type = await SecurityService.instance.getCredentialType();
      final rem = await SecurityService.instance.getRemainingCooldownSeconds();
      if (!mounted) return;
      setState(() {
        _pinLength = type == LockCredentialType.pin4Legacy ? 4 : 6;
      });
      if (rem > 0) {
        _startCooldown(rem);
      }
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    setState(() {
      _cooldownSeconds = seconds;
      _errorMessage = widget.isVi
          ? 'Nhập sai nhiều lần · Thử lại sau ${_cooldownSeconds}s'
          : 'Too many attempts · Try again in ${_cooldownSeconds}s';
    });
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() {
          _cooldownSeconds = 0;
          _errorMessage = null;
        });
      } else {
        setState(() {
          _cooldownSeconds--;
          _errorMessage = widget.isVi
              ? 'Nhập sai nhiều lần · Thử lại sau ${_cooldownSeconds}s'
              : 'Too many attempts · Try again in ${_cooldownSeconds}s';
        });
      }
    });
  }

  void _triggerErrorShake(String msg) {
    HapticFeedback.heavyImpact();
    if (!JotlookMotion.reduceMotion(context)) {
      _shakeController.forward(from: 0.0);
    }
    setState(() {
      _pin = '';
      _errorMessage = msg;
    });
  }

  Future<void> _tryBiometric() async {
    if (_verifying || _completed) return;
    final ok = await SecurityService.instance.authenticateBiometric(
      isVi: widget.isVi,
    );
    if (ok && mounted && !_completed) {
      _completed = true;
      widget.onSuccess('');
    }
  }

  Future<void> _onDigit(String d) async {
    if (_verifying || _completed) return;
    if (_pin.length >= _pinLength || _cooldownSeconds > 0) return;
    HapticFeedback.lightImpact();
    setState(() {
      _errorMessage = null;
      _pin += d;
    });
    if (_pin.length == _pinLength) {
      _verifying = true;
      try {
        if (widget.isSetup) {
          if (_firstSetupPin == null) {
            final entered = _pin;
            await Future<void>.delayed(const Duration(milliseconds: 120));
            if (!mounted) return;
            setState(() {
              _firstSetupPin = entered;
              _pin = '';
            });
          } else if (_pin == _firstSetupPin) {
            _completed = true;
            widget.onSuccess(_pin);
          } else {
            setState(() => _firstSetupPin = null);
            _triggerErrorShake(
              widget.isVi
                  ? 'Mã PIN không khớp, vui lòng đặt lại'
                  : 'PINs do not match, please try again',
            );
          }
        } else {
          final ok = await SecurityService.instance.verifyPin(_pin);
          if (!mounted) return;
          if (ok) {
            _completed = true;
            widget.onSuccess(_pin);
          } else {
            final rem =
                await SecurityService.instance.getRemainingCooldownSeconds();
            if (!mounted) return;
            if (rem > 0) {
              _triggerErrorShake(
                widget.isVi
                    ? 'Nhập sai nhiều lần · Thử lại sau ${rem}s'
                    : 'Too many attempts · Try again in ${rem}s',
              );
              _startCooldown(rem);
            } else {
              _triggerErrorShake(
                widget.isVi ? 'Mã PIN không đúng' : 'Incorrect PIN',
              );
            }
          }
        }
      } finally {
        _verifying = false;
      }
    }
  }

  void _onBackspace() {
    if (_verifying || _completed) return;
    if (_pin.isEmpty) {
      if (widget.isSetup && _firstSetupPin != null) {
        HapticFeedback.selectionClick();
        setState(() => _firstSetupPin = null);
      }
      return;
    }
    HapticFeedback.lightImpact();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final durMicro = JotlookMotion.resolve(context, JotlookMotion.micro);
    final durComp = JotlookMotion.resolve(context, JotlookMotion.component);
    final title = widget.isSetup
        ? (_firstSetupPin == null
            ? (widget.isVi
                ? 'Đặt mã PIN $_pinLength số'
                : 'Set $_pinLength-digit PIN')
            : (widget.isVi
                ? 'Xác nhận lại mã PIN'
                : 'Confirm $_pinLength-digit PIN'))
        : (widget.isVi ? 'Nhập mã PIN Jotlook' : 'Enter Jotlook PIN');

    return Scaffold(
      backgroundColor: tokens.background,
      body: SafeArea(
        child: Column(
          children: [
            JotlookTopBar(
              left: widget.onCancel != null
                  ? StrokeIconButton(
                      icon: LucideIcons.x,
                      tooltip: widget.isVi ? 'Đóng' : 'Close',
                      onTap: widget.onCancel,
                    )
                  : null,
              center: const SizedBox.shrink(),
            ),
            const Spacer(),
            const JotlookBrandMark(size: 48),
            const SizedBox(height: JotlookSpacing.s20),
            AnimatedSwitcher(
              duration: durComp,
              switchInCurve: kEditorialCurve,
              child: Text(
                title,
                key: ValueKey(title),
                style: JotlookTypography.title(tokens.textPrimary),
              ),
            ),
            if (widget.isSetup && _firstSetupPin == null) ...[
              const SizedBox(height: JotlookSpacing.s8),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JotlookSpacing.s32,
                ),
                child: Text(
                  widget.isVi
                      ? 'Dữ liệu chỉ lưu ngoại tuyến trên máy. Hãy ghi nhớ PIN và sao lưu định kỳ — Jotlook không tự xóa dữ liệu khi nhập sai.'
                      : 'Data stays offline on your device. Remember your PIN & keep backups — Jotlook never auto-wipes on wrong attempts.',
                  textAlign: TextAlign.center,
                  style: JotlookTypography.caption(tokens.textSecondary),
                ),
              ),
            ],
            const SizedBox(height: JotlookSpacing.s20),
            AnimatedBuilder(
              animation: _shakeController,
              builder: (_, child) {
                final t = _shakeController.value;
                final dx = (t <= 0.0 || t >= 1.0)
                    ? 0.0
                    : 13.0 * math.exp(-4.0 * t) * math.sin(t * math.pi * 6.0);
                return Transform.translate(
                  offset: Offset(dx, 0),
                  child: child,
                );
              },
              child: Semantics(
                label: widget.isVi
                    ? 'Đã nhập ${_pin.length} trên $_pinLength chữ số'
                    : '${_pin.length} of $_pinLength digits entered',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < _pinLength; i++)
                      Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: _pinLength == 6
                              ? JotlookSpacing.s8
                              : JotlookSpacing.s12,
                        ),
                        child: AnimatedScale(
                          scale: i < _pin.length ? 1.15 : 1.0,
                          duration: durMicro,
                          curve: JotlookMotion.standardCurve,
                          child: AnimatedContainer(
                            duration: durMicro,
                            curve: kEditorialCurve,
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _errorMessage != null
                                  ? tokens.error
                                  : (i < _pin.length
                                      ? tokens.brandAccent
                                      : tokens.surfaceSecondary),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: JotlookSpacing.s24,
                  vertical: JotlookSpacing.s4,
                ),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: durMicro,
                    child: _errorMessage != null
                        ? Row(
                            key: ValueKey(_errorMessage),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.circleAlert,
                                size: 13,
                                color: tokens.error,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  _errorMessage!,
                                  textAlign: TextAlign.center,
                                  style: JotlookTypography.caption(tokens.error)
                                      .copyWith(fontWeight: FontWeight.w500),
                                ),
                              ),
                            ],
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
            const Spacer(),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final row in const [
                    ['1', '2', '3'],
                    ['4', '5', '6'],
                    ['7', '8', '9'],
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: JotlookSpacing.s12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          for (final digit in row)
                            _PinKeypadButton(
                              digit: digit,
                              tokens: tokens,
                              onTap: () => _onDigit(digit),
                            ),
                        ],
                      ),
                    ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: (!widget.isSetup && widget.biometricEnabled)
                            ? Center(
                                child: StrokeIconButton(
                                  icon: LucideIcons.fingerprintPattern,
                                  size: 24,
                                  color: tokens.brandAccent,
                                  tooltip: widget.isVi
                                      ? 'Mở bằng sinh trắc học'
                                      : 'Biometric unlock',
                                  onTap: _tryBiometric,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                      _PinKeypadButton(
                        digit: '0',
                        tokens: tokens,
                        onTap: () => _onDigit('0'),
                      ),
                      SizedBox(
                        width: 72,
                        height: 72,
                        child: Center(
                          child: StrokeIconButton(
                            icon: LucideIcons.delete,
                            size: 22,
                            color: tokens.textSecondary,
                            tooltip: widget.isVi ? 'Xóa chữ số' : 'Backspace',
                            onTap: _onBackspace,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: JotlookSpacing.s32),
          ],
        ),
      ),
    );
  }
}

class _PinKeypadButton extends StatefulWidget {
  const _PinKeypadButton({
    required this.digit,
    required this.tokens,
    required this.onTap,
  });

  final String digit;
  final JotlookThemeTokens tokens;
  final VoidCallback onTap;

  @override
  State<_PinKeypadButton> createState() => _PinKeypadButtonState();
}

class _PinKeypadButtonState extends State<_PinKeypadButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final dur = JotlookMotion.resolve(context, JotlookMotion.instant);
    return Semantics(
      button: true,
      label: widget.digit,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.92 : 1.0,
          duration: dur,
          curve: kEditorialCurve,
          child: AnimatedContainer(
            duration: dur,
            curve: kEditorialCurve,
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _pressed ? tokens.selectedSurface : tokens.surface,
            ),
            child: Text(
              widget.digit,
              style: JotlookTypography.numeric(
                tokens.textPrimary,
                size: 26,
                weight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
