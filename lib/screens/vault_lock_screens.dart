// lib/screens/vault_lock_screens.dart
//
// The screens that stand in front of the Safe Vault: choosing a PIN (with
// optional fingerprint or face unlock) and entering it. Laid out like a bank
// app: big dots, a number pad, no keyboard.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/localization_service.dart';
import '../services/vault_lock_service.dart';
import '../theme.dart';

String _t(String key) => LocalizationService.tr(key);

/// The row of dots that fill as digits are entered.
class PinDots extends StatelessWidget {
  const PinDots({super.key, required this.length, required this.filled});

  final int length;
  final int filled;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$filled of $length digits entered',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < length; i++)
            Container(
              width: 16,
              height: 16,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < filled ? AppColors.primary : Colors.transparent,
                border: Border.all(color: AppColors.primary, width: 2),
              ),
            ),
        ],
      ),
    );
  }
}

/// A 3x4 number pad. Large targets: this is used one-handed, often by people
/// who find small buttons hard.
class PinPad extends StatelessWidget {
  const PinPad({
    super.key,
    required this.onDigit,
    required this.onBackspace,
    this.enabled = true,
    this.extra,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final bool enabled;

  /// Shown bottom-left, e.g. the fingerprint button.
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    Widget key(Widget child, VoidCallback? onTap, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.md),
              onTap: enabled ? onTap : null,
              child: SizedBox(height: 60, child: Center(child: child)),
            ),
          ),
        ),
      ),
    );

    Widget digit(String d) =>
        key(Text(d, style: AppText.display.copyWith(fontSize: 26)), () {
          HapticFeedback.selectionClick();
          onDigit(d);
        }, d);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in const [
            ['1', '2', '3'],
            ['4', '5', '6'],
            ['7', '8', '9'],
          ])
            Row(children: [for (final d in row) digit(d)]),
          Row(
            children: [
              Expanded(
                child: Padding(padding: const EdgeInsets.all(5), child: extra),
              ),
              digit('0'),
              key(
                const Icon(Icons.backspace_outlined),
                onBackspace,
                'Delete last digit',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Setting a PIN ───────────────────────────────────────────────────────────

class VaultSetupView extends StatefulWidget {
  const VaultSetupView({
    super.key,
    required this.service,
    required this.onDone,
  });

  final VaultLockService service;
  final VoidCallback onDone;

  @override
  State<VaultSetupView> createState() => _VaultSetupViewState();
}

enum _Step { length, enter, confirm, biometric }

class _VaultSetupViewState extends State<VaultSetupView> {
  _Step _step = _Step.length;
  int _len = 4;
  String _entered = '';
  String _first = '';
  String? _message;
  BiometricKind _kind = BiometricKind.none;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.service.availability().then((k) {
      if (mounted) setState(() => _kind = k);
    });
  }

  void _digit(String d) {
    if (_entered.length >= _len || _busy) return;
    setState(() {
      _entered += d;
      _message = null;
    });
    if (_entered.length == _len) {
      // Let the last dot show before moving on.
      Future<void>.delayed(const Duration(milliseconds: 180), _complete);
    }
  }

  void _back() {
    if (_entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  Future<void> _complete() async {
    if (!mounted) return;
    if (_step == _Step.enter) {
      final weak = VaultLockService.weakness(_entered);
      if (weak != null) {
        setState(() {
          _message = _t(weak);
          _entered = '';
        });
        return;
      }
      setState(() {
        _first = _entered;
        _entered = '';
        _step = _Step.confirm;
      });
    } else if (_step == _Step.confirm) {
      if (_entered != _first) {
        setState(() {
          _message = _t('vault_mismatch');
          _entered = '';
          _first = '';
          _step = _Step.enter;
        });
        return;
      }
      setState(() => _busy = true);
      await widget.service.setPin(_first);
      if (!mounted) return;
      if (_kind != BiometricKind.none) {
        setState(() {
          _busy = false;
          _step = _Step.biometric;
        });
      } else {
        widget.onDone();
      }
    }
  }

  String get _bioLabel => switch (_kind) {
    BiometricKind.face => _t('vault_bio_face'),
    BiometricKind.fingerprint => _t('vault_bio_fingerprint'),
    _ => _t('vault_bio_generic'),
  };

  Future<void> _enableBio() async {
    setState(() => _busy = true);
    final ok = await widget.service.enableBiometric(_t('vault_unlock_bio'));
    if (!mounted) return;
    if (ok) {
      widget.onDone();
    } else {
      setState(() {
        _busy = false;
        _message = _t('vault_bio_failed');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: switch (_step) {
            _Step.length => _lengthStep(),
            _Step.biometric => _biometricStep(),
            _ => _pinStep(),
          },
        ),
      ),
    );
  }

  Widget _header(IconData icon, String title, String? sub) => Column(
    children: [
      Icon(icon, size: 44, color: AppColors.primary),
      const SizedBox(height: AppSpacing.md),
      Text(title, style: AppText.heading, textAlign: TextAlign.center),
      if (sub != null) ...[
        const SizedBox(height: AppSpacing.sm),
        Text(sub, style: AppText.secondary, textAlign: TextAlign.center),
      ],
    ],
  );

  Widget _lengthStep() => Column(
    children: [
      _header(Icons.lock_rounded, _t('vault_set_title'), _t('vault_set_intro')),
      const SizedBox(height: AppSpacing.xl),
      SegmentedButton<int>(
        segments: [
          ButtonSegment(value: 4, label: Text(_t('vault_len_4'))),
          ButtonSegment(value: 6, label: Text(_t('vault_len_6'))),
        ],
        selected: {_len},
        onSelectionChanged: (s) => setState(() => _len = s.first),
      ),
      const SizedBox(height: AppSpacing.xl),
      ElevatedButton(
        onPressed: () => setState(() => _step = _Step.enter),
        style: ElevatedButton.styleFrom(minimumSize: const Size(220, 52)),
        child: Text(_t('vault_continue')),
      ),
    ],
  );

  Widget _pinStep() => Column(
    children: [
      _header(
        Icons.pin_outlined,
        _step == _Step.enter ? _t('vault_enter_new') : _t('vault_confirm'),
        _message,
      ),
      const SizedBox(height: AppSpacing.xl),
      PinDots(length: _len, filled: _entered.length),
      const SizedBox(height: AppSpacing.xl),
      PinPad(onDigit: _digit, onBackspace: _back, enabled: !_busy),
    ],
  );

  Widget _biometricStep() => Column(
    children: [
      _header(
        _kind == BiometricKind.face ? Icons.face_rounded : Icons.fingerprint,
        _t('vault_bio_title'),
        _t('vault_bio_note'),
      ),
      if (_message != null) ...[
        const SizedBox(height: AppSpacing.md),
        Text(_message!, style: AppText.secondary, textAlign: TextAlign.center),
      ],
      const SizedBox(height: AppSpacing.xl),
      ElevatedButton(
        onPressed: _busy ? null : _enableBio,
        style: ElevatedButton.styleFrom(minimumSize: const Size(260, 52)),
        child: Text(_bioLabel, textAlign: TextAlign.center),
      ),
      TextButton(
        onPressed: _busy ? null : widget.onDone,
        style: TextButton.styleFrom(minimumSize: const Size(220, 48)),
        child: Text(_t('vault_bio_skip')),
      ),
    ],
  );
}

// ── Entering the PIN ────────────────────────────────────────────────────────

class VaultUnlockView extends StatefulWidget {
  const VaultUnlockView({
    super.key,
    required this.service,
    required this.length,
    required this.biometric,
    required this.onUnlocked,
    required this.onReset,
  });

  final VaultLockService service;
  final int length;

  /// What fingerprint/face unlock is available and turned on; none if off.
  final BiometricKind biometric;
  final VoidCallback onUnlocked;

  /// The person chose to wipe the vault and start again.
  final Future<void> Function() onReset;

  @override
  State<VaultUnlockView> createState() => _VaultUnlockViewState();
}

class _VaultUnlockViewState extends State<VaultUnlockView> {
  String _entered = '';
  String? _message;
  bool _checking = false;
  DateTime? _lockedUntil;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _refreshLock();
    if (widget.biometric != BiometricKind.none) {
      // Offer it straight away, as banks do. The PIN pad stays usable.
      WidgetsBinding.instance.addPostFrameCallback((_) => _useBiometric());
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _refreshLock() async {
    final until = await widget.service.lockedUntil();
    if (!mounted) return;
    setState(() => _lockedUntil = until);
    _tick?.cancel();
    if (until != null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (!until.isAfter(DateTime.now())) {
          _tick?.cancel();
          setState(() {
            _lockedUntil = null;
            _message = null;
          });
        } else {
          setState(() {});
        }
      });
    }
  }

  Future<void> _useBiometric() async {
    if (!mounted || _checking) return;
    if (await widget.service.authenticate(_t('vault_unlock_bio'))) {
      widget.onUnlocked();
    }
  }

  void _digit(String d) {
    if (_entered.length >= widget.length || _checking || _lockedUntil != null) {
      return;
    }
    setState(() {
      _entered += d;
      _message = null;
    });
    if (_entered.length == widget.length) {
      Future<void>.delayed(const Duration(milliseconds: 120), _verify);
    }
  }

  void _back() {
    if (_entered.isEmpty) return;
    setState(() => _entered = _entered.substring(0, _entered.length - 1));
  }

  Future<void> _verify() async {
    if (!mounted) return;
    setState(() => _checking = true);
    PinResult result;
    try {
      result = await widget.service.verify(_entered);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _entered = '';
        _message = _t('vault_error');
      });
      return;
    }
    if (!mounted) return;
    switch (result) {
      case PinOk():
        widget.onUnlocked();
      case PinWrong(:final triesBeforeLock):
        HapticFeedback.heavyImpact();
        setState(() {
          _checking = false;
          _entered = '';
          _message = _t('vault_wrong').replaceAll('{n}', '$triesBeforeLock');
        });
      case PinLocked():
        HapticFeedback.heavyImpact();
        setState(() {
          _checking = false;
          _entered = '';
        });
        await _refreshLock();
    }
  }

  String _remaining() {
    final left = _lockedUntil!.difference(DateTime.now());
    final s = left.inSeconds < 1 ? 1 : left.inSeconds;
    return s >= 60 ? '${(s / 60).ceil()} min' : '$s s';
  }

  Future<void> _forgot() async {
    final reset = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('vault_forgot')),
        content: Text(_t('vault_forgot_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('vault_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.danger),
            child: Text(_t('vault_reset')),
          ),
        ],
      ),
    );
    if (reset != true || !mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_t('vault_reset_confirm')),
        content: Text(_t('vault_reset_body')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(_t('vault_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
            child: Text(_t('vault_reset')),
          ),
        ],
      ),
    );
    if (sure == true) await widget.onReset();
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lockedUntil != null;
    final bio = widget.biometric;
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            children: [
              const Icon(
                Icons.lock_rounded,
                size: 44,
                color: AppColors.primary,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                _t('vault_unlock_title'),
                style: AppText.heading,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: 44,
                child: Text(
                  locked
                      ? _t('vault_wait').replaceAll('{t}', _remaining())
                      : (_message ?? ''),
                  style: AppText.secondary.copyWith(
                    color: (locked || _message != null)
                        ? AppColors.danger
                        : null,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              PinDots(length: widget.length, filled: _entered.length),
              const SizedBox(height: AppSpacing.xl),
              PinPad(
                onDigit: _digit,
                onBackspace: _back,
                enabled: !locked && !_checking,
                extra: bio == BiometricKind.none
                    ? null
                    : Semantics(
                        button: true,
                        label: _t('vault_unlock_bio'),
                        child: IconButton(
                          onPressed: _useBiometric,
                          iconSize: 30,
                          color: AppColors.primary,
                          icon: Icon(
                            bio == BiometricKind.face
                                ? Icons.face_rounded
                                : Icons.fingerprint,
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: AppSpacing.md),
              TextButton(
                onPressed: _forgot,
                style: TextButton.styleFrom(minimumSize: const Size(200, 48)),
                child: Text(_t('vault_forgot')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
