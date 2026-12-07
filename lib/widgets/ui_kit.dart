// lib/widgets/ui_kit.dart
//
// The shared component vocabulary for ScamShield's screens.
//
// Before this existed, every screen hand-rolled its own Container with its own
// padding, radius, border alpha and shadow — which is why "a card" looked
// subtly different on Home, History, Family and Profile, and why changing the
// look of anything meant editing twenty files. These are the pieces screens
// compose from now, so consistency is the default rather than something each
// screen has to remember.
//
// Deliberately small. Six components covers essentially every layout in the
// app; a kit that tries to cover every case stops being learnable and screens
// go back to hand-rolling.

import 'package:flutter/material.dart';

import '../theme.dart';

// ── Verdicts ─────────────────────────────────────────────────────────────────

/// The three answers ScamShield can give. Everything about how a verdict looks
/// and what it tells the user to do lives here, so the Scan screen, History,
/// Home and Simple Mode cannot drift into describing the same result three
/// different ways — which they previously did.
enum Verdict { safe, caution, scam }

class VerdictStyle {
  final Verdict verdict;
  final Color color;

  /// A pale tint of [color], for chips and quiet backgrounds.
  final Color wash;
  final IconData icon;

  /// The one-word answer.
  final String label;

  /// The answer as a sentence, for the big verdict panel.
  final String headline;

  /// What to actually do about it. This is the part that matters: a risk score
  /// is a measurement, and someone mid-scam needs an instruction.
  final String advice;

  const VerdictStyle({
    required this.verdict,
    required this.color,
    required this.wash,
    required this.icon,
    required this.label,
    required this.headline,
    required this.advice,
  });
}

/// Maps the stored classification string ('safe' | 'suspicious' | 'scam') to
/// its presentation. Unknown values fall back to caution rather than safe —
/// telling someone a message is fine because we failed to parse our own
/// verdict is the one mistake worth engineering against.
VerdictStyle verdictStyleFor(String classification) {
  switch (classification.trim().toLowerCase()) {
    case 'scam':
      return const VerdictStyle(
        verdict: Verdict.scam,
        color: AppColors.danger,
        wash: AppColors.dangerWash,
        icon: Icons.dangerous_rounded,
        label: 'Scam',
        headline: 'This is a scam',
        advice:
            'Do not reply, tap any link, or send money. It is safe to delete this.',
      );
    case 'safe':
      return const VerdictStyle(
        verdict: Verdict.safe,
        color: AppColors.success,
        wash: AppColors.successWash,
        icon: Icons.check_circle_rounded,
        label: 'Looks safe',
        headline: 'This looks safe',
        advice:
            'Nothing dangerous found. Still never share a code with someone who '
            'contacted you first.',
      );
    default:
      return const VerdictStyle(
        verdict: Verdict.caution,
        color: AppColors.warning,
        wash: AppColors.warningWash,
        icon: Icons.warning_rounded,
        label: 'Be careful',
        headline: 'Be careful with this',
        advice: 'This may not be genuine. Do not send money or share any code.',
      );
  }
}

/// A compact verdict chip for lists and headers.
///
/// Always icon + word, never colour alone: roughly one in twelve men has some
/// form of colour blindness, and red/green is the pair they most often can't
/// separate — which happens to be exactly the distinction this app exists to
/// communicate.
class VerdictBadge extends StatelessWidget {
  final String classification;
  final bool compact;

  const VerdictBadge(this.classification, {super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final v = verdictStyleFor(classification);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: v.wash,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(v.icon, color: v.color, size: compact ? 13 : 15),
          const SizedBox(width: 5),
          Text(
            v.label,
            style: TextStyle(
              color: v.color,
              fontSize: compact ? 13 : 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// The answer, as the loudest thing in the app.
///
/// The only place a large area is filled with saturated colour, so nothing
/// else on any screen competes with it. Icon, a sentence and an instruction:
/// someone reading this may be about to tap a link or send money, so the
/// first thing they meet is what to do. Detail goes in a separate panel below.
class VerdictPanel extends StatelessWidget {
  final String classification;

  /// Overrides the shared headline (e.g. a translated one).
  final String? headline;

  /// Overrides the shared advice.
  final String? advice;

  /// Actions placed on the panel, such as "Report this scam".
  final List<Widget> actions;

  /// Bigger icon and advice text, for Simple Mode.
  final bool large;

  const VerdictPanel(
    this.classification, {
    super.key,
    this.headline,
    this.advice,
    this.actions = const [],
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final v = verdictStyleFor(classification);
    return Semantics(
      container: true,
      liveRegion: true,
      label: '${headline ?? v.headline}. ${advice ?? v.advice}',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.xxl),
        decoration: BoxDecoration(
          color: v.color,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: ExcludeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(v.icon, color: AppColors.onVerdict, size: large ? 56 : 40),
              const SizedBox(height: AppSpacing.md),
              Text(
                headline ?? v.headline,
                style: AppText.display.copyWith(color: AppColors.onVerdict),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                advice ?? v.advice,
                style: AppText.body.copyWith(
                  color: AppColors.onVerdict,
                  fontWeight: FontWeight.w600,
                  fontSize: large ? 19 : null,
                ),
              ),
              if (actions.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                ...actions,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A white button for use on a [VerdictPanel].
class VerdictPanelButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final Color verdictColor;

  const VerdictPanelButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    required this.verdictColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.onVerdict,
          foregroundColor: verdictColor,
          iconColor: verdictColor,
          minimumSize: const Size.fromHeight(52),
        ),
      ),
    );
  }
}

// ── Surfaces ─────────────────────────────────────────────────────────────────

/// The standard raised surface: one radius, one border, one padding.
///
/// [tone] tints the border and background for the rare case where a card
/// carries a verdict — used for the scan result, not for decoration.
class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? tone;

  const AppCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.tone,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = tone?.withValues(alpha: 0.30) ?? AppColors.surfaceLight;
    final content = Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: tone?.withValues(alpha: 0.07) ?? AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: content,
      ),
    );
  }
}

/// A labelled group of content. The label is sentence case and muted — the
/// replacement for the old ALL-CAPS, letter-spaced section headers.
class AppSection extends StatelessWidget {
  final String label;
  final Widget child;

  /// Optional right-aligned action ("See all").
  final String? actionLabel;
  final VoidCallback? onAction;

  const AppSection({
    super.key,
    required this.label,
    required this.child,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label, style: AppText.label)),
            if (actionLabel != null && onAction != null)
              TextButton(
                onPressed: onAction,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(actionLabel!),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        child,
      ],
    );
  }
}

// ── Rows ─────────────────────────────────────────────────────────────────────

/// The workhorse row: leading icon, title, optional subtitle, optional
/// trailing. Used for settings, menus and any tappable list item.
///
/// The icon sits in a neutral tile rather than being tinted a different colour
/// per row. Twelve differently-coloured icons in a settings list is twelve
/// things competing for attention, none of which is the one the user came for.
class AppListRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// For genuinely destructive rows only (delete account, erase data).
  final bool destructive;

  const AppListRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final tint = destructive ? AppColors.danger : AppColors.textPrimary;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: 14,
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: destructive
                      ? AppColors.dangerWash
                      : AppColors.background,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, size: 22, color: tint),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: AppText.subheading.copyWith(color: tint),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: AppText.secondary),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: AppSpacing.sm),
                trailing!,
              ] else if (onTap != null)
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                  size: 22,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Groups [AppListRow]s into one card with hairlines between them, the way a
/// settings list is expected to look.
class AppListGroup extends StatelessWidget {
  final List<Widget> children;

  const AppListGroup({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            // Inset so the rule starts at the text, not the card edge — it
            // separates rows without cutting the card in half.
            if (i != children.length - 1)
              const Padding(
                padding: EdgeInsets.only(left: 68, right: AppSpacing.lg),
                child: Divider(height: 1),
              ),
          ],
        ],
      ),
    );
  }
}

// ── Empty states ─────────────────────────────────────────────────────────────

/// What a screen shows when it has nothing — which, for a brand-new install,
/// is most screens. Treated as a real state with an action rather than a
/// shrug, because it is the first thing a new user actually sees.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        vertical: AppSpacing.xxxl,
        horizontal: AppSpacing.xl,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.surfaceLight),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: AppColors.textSecondary),
          const SizedBox(height: AppSpacing.md),
          Text(title, style: AppText.subheading, textAlign: TextAlign.center),
          const SizedBox(height: AppSpacing.xs),
          Text(message, style: AppText.secondary, textAlign: TextAlign.center),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: AppSpacing.lg),
            OutlinedButton(
              onPressed: onAction,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              ),
              child: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}
