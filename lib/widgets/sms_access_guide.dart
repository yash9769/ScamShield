// lib/widgets/sms_access_guide.dart
//
// Shown when Android refuses the SMS permission. On phones where ScamShield
// was installed from an APK file (not the Play Store), Android 13+ blocks the
// permission until the person switches on "Allow restricted settings" in
// App info. There is no way to do that from inside the app, so this shows
// them how: a looping animated walkthrough (zooms into each tap target and
// fades between steps), the same steps in words, and a button that jumps
// straight to this app's settings page.
//
// The walkthrough is drawn with Flutter widgets rather than a video file, so
// it works offline, adds nothing to the APK size, and follows the app theme.

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../theme.dart';

/// Shows the guide. Returns true when the person says they have allowed it
/// and wants the app to try the permission again.
Future<bool> showSmsAccessGuide(BuildContext context) async {
  final retry = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => const _SmsAccessGuideSheet(),
  );
  return retry == true;
}

class _SmsAccessGuideSheet extends StatelessWidget {
  const _SmsAccessGuideSheet();

  static const _steps = <String>[
    'Tap Open app settings below.',
    'Three-dot menu (top right) → Allow restricted settings.',
    'Confirm with your PIN or fingerprint.',
    'Permissions → SMS → Allow, then return.',
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.surfaceLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'One setting to switch on',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Android blocks SMS for sideloaded apps.',
            style: TextStyle(color: AppColors.textSecondary, height: 1.4),
          ),
          const SizedBox(height: 12),
          const SmsGuideAnimation(),
          const SizedBox(height: 12),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < _steps.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 22,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                color: AppColors.onPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _steps[i],
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: openAppSettings,
              icon: const Icon(Icons.settings_outlined),
              label: const Text('Open app settings'),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('I allowed it, try again'),
            ),
          ),
          Align(
            child: TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// The looping walkthrough
// ─────────────────────────────────────────────────────────────────────────────

class _Scene {
  const _Scene({
    required this.caption,
    required this.focus,
    required this.zoom,
  });
  final String caption;
  final Alignment focus; // where the camera pushes in
  final double zoom; // final scale of the push-in
}

class SmsGuideAnimation extends StatefulWidget {
  const SmsGuideAnimation({super.key});

  @override
  State<SmsGuideAnimation> createState() => _SmsGuideAnimationState();
}

class _SmsGuideAnimationState extends State<SmsGuideAnimation>
    with SingleTickerProviderStateMixin {
  static const _scenes = <_Scene>[
    _Scene(
      caption: '1  App info: tap the three dots',
      focus: Alignment.center,
      zoom: 1.15,
    ),
    _Scene(
      caption: '2  Tap "Allow restricted settings"',
      focus: Alignment.center,
      zoom: 1.15,
    ),
    _Scene(
      caption: '3  Confirm with PIN or fingerprint',
      focus: Alignment.center,
      zoom: 1.2,
    ),
    _Scene(
      caption: '4  Permissions → SMS → Allow',
      focus: Alignment.center,
      zoom: 1.15,
    ),
  ];

  static const _sceneSeconds = 4;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: _sceneSeconds * 4),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = (MediaQuery.sizeOf(context).height * 0.3).clamp(180.0, 260.0);
    return Container(
      height: h,
      decoration: BoxDecoration(
        color: const Color(0xFF0F1E36),
        borderRadius: BorderRadius.circular(18),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final v = _c.value * _scenes.length;
            final i = v.floor().clamp(0, _scenes.length - 1);
            final t = v - i; // 0..1 inside this scene
            final fade =
                (t / 0.12).clamp(0.0, 1.0) * ((1 - t) / 0.12).clamp(0.0, 1.0);
            final scene = _scenes[i];
            final scale = 1 + (scene.zoom - 1) * Curves.easeInOut.transform(t);
            return Column(
              children: [
                Expanded(
                  child: Opacity(
                    opacity: fade,
                    child: Center(
                      child: SizedBox.expand(
                        child: ClipRect(
                          child: Transform.scale(
                            scale: scale,
                            alignment: scene.focus,
                            child: Container(
                              color: const Color(0xFF1E1E21),
                              child: FittedBox(
                                fit: BoxFit.contain,
                                child: SizedBox(
                                  width: 340,
                                  height: 200,
                                  child: _MockScreen(scene: i, t: t),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(
                  height: 34,
                  alignment: Alignment.center,
                  child: Opacity(
                    opacity: fade,
                    child: Text(
                      scene.caption,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A simplified Android settings screen for each step. [t] is progress
/// through the scene so highlights can pulse and the toggle can flip.
class _MockScreen extends StatelessWidget {
  const _MockScreen({required this.scene, required this.t});
  final int scene;
  final double t;

  static const _bg = Color(0xFF1E1E21);
  static const _card = Color(0xFF2B2B30);
  static const _text = Color(0xFFEDEDF0);
  static const _dim = Color(0xFF9A9AA3);

  Widget _ring(Widget child, {bool on = true}) {
    final pulse = 0.5 + 0.5 * (1 - (t * 6 % 1 - 0.5).abs() * 2);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: on
              ? const Color(0xFFFFC857).withValues(alpha: 0.4 + 0.6 * pulse)
              : Colors.transparent,
          width: 2,
        ),
      ),
      child: child,
    );
  }

  Widget _topBar({bool menuHighlighted = false}) => Padding(
    padding: const EdgeInsets.fromLTRB(34, 14, 34, 4),
    child: Row(
      children: [
        const Icon(Icons.arrow_back, color: _text, size: 18),
        const Spacer(),
        _ring(
          const Icon(Icons.more_vert, color: _text, size: 18),
          on: menuHighlighted,
        ),
      ],
    ),
  );

  Widget _header() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 6),
    child: Column(
      children: [
        Icon(Icons.shield_outlined, color: Color(0xFFB9C6FF), size: 34),
        SizedBox(height: 4),
        Text('ScamShield', style: TextStyle(color: _text, fontSize: 14)),
      ],
    ),
  );

  Widget _row(String label, {Widget? trailing}) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 34, vertical: 3),
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: _card,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: _text, fontSize: 11),
          ),
        ),
        ?trailing,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    switch (scene) {
      case 0:
        return Container(
          color: _bg,
          child: Column(
            children: [
              _topBar(menuHighlighted: true),
              _header(),
              _row('Notifications'),
              _row('Permissions'),
            ],
          ),
        );
      case 1:
        return Container(
          color: _bg,
          child: Stack(
            children: [
              Column(children: [_topBar(), _header(), _row('Permissions')]),
              Positioned(
                right: 34,
                top: 40,
                child: Opacity(
                  opacity: (t * 6).clamp(0.0, 1.0),
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _ring(
                      const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        child: Text(
                          'Allow restricted settings',
                          style: TextStyle(color: _text, fontSize: 9),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      case 2:
        return Container(
          color: _bg,
          alignment: Alignment.center,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 44, vertical: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Confirm it’s you',
                  style: TextStyle(color: _text, fontSize: 13),
                ),
                const SizedBox(height: 12),
                _ring(
                  Icon(
                    Icons.fingerprint,
                    color: Color.lerp(
                      _dim,
                      const Color(0xFF7BE0A0),
                      (t * 1.6).clamp(0.0, 1.0),
                    ),
                    size: 44,
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'PIN · Pattern · Fingerprint',
                  style: TextStyle(color: _dim, fontSize: 10),
                ),
              ],
            ),
          ),
        );
      default:
        final on = t > 0.45;
        return Container(
          color: _bg,
          child: Column(
            children: [
              _topBar(),
              const Padding(
                padding: EdgeInsets.all(8),
                child: Text(
                  'SMS',
                  style: TextStyle(color: _text, fontSize: 16),
                ),
              ),
              _row('Allowed', trailing: _radio(on)),
              _row('Don’t allow', trailing: _radio(!on)),
            ],
          ),
        );
    }
  }

  Widget _radio(bool selected) => Icon(
    selected ? Icons.radio_button_checked : Icons.radio_button_off,
    color: selected ? const Color(0xFFFFC857) : _dim,
    size: 16,
  );
}
