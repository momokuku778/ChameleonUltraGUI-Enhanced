import 'dart:ui' show ImageFilter;

import 'package:chameleonultragui/helpers/auto_card_switch.dart';
import 'package:flutter/material.dart';

/// Frosted banner shown at the top of the read-card page.
///
/// Displays the auto card switch master switch, a pause/resume control
/// (it automatically reads "已暂停" while a card read is in progress, since
/// the page pauses auto switching during manual operations), and tappable
/// help text.
class AutoCardSwitchPanel extends StatefulWidget {
  const AutoCardSwitchPanel({super.key});

  @override
  State<AutoCardSwitchPanel> createState() => _AutoCardSwitchPanelState();
}

class _AutoCardSwitchPanelState extends State<AutoCardSwitchPanel> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final autoSwitch = AutoCardSwitch.instance;
    final enabled = autoSwitch.isEnabled;
    final paused = autoSwitch.isPaused();

    return AnimatedBuilder(
      animation: autoSwitch,
      builder: (context, _) {
        final isPaused = autoSwitch.isPaused();
        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface
                      .withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: theme.colorScheme.outlineVariant
                        .withValues(alpha: 0.4),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: theme.colorScheme.shadow
                          .withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.swap_horiz_rounded,
                          size: 20,
                          color: enabled
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '自动切卡',
                                style: theme.textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                paused
                                    ? '已暂停'
                                    : (enabled ? '检测到卡片自动切换卡槽' : '已关闭'),
                                style: theme.textTheme.labelSmall
                                    ?.copyWith(
                                      color: paused
                                          ? theme.colorScheme.error
                                          : theme.colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        _PauseResumeButton(
                          paused: isPaused,
                          onTap: () {
                            if (isPaused) {
                              autoSwitch.resumeDeviceAutoSwitch();
                            } else {
                              autoSwitch.pauseDeviceAutoSwitch();
                            }
                          },
                        ),
                        Switch(
                          value: enabled,
                          onChanged: (value) =>
                              autoSwitch.saveEnabled(value),
                        ),
                        IconButton(
                          tooltip: '说明',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.help_outline_rounded, size: 20),
                          onPressed: () {
                            setState(() => _expanded = !_expanded);
                          },
                        ),
                      ],
                    ),
                    AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeInOut,
                      child: _expanded
                          ? Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                '自动切卡：检测到卡片时自动切换到对应卡槽；'
                                '点暂停可在手动操作时锁定卡槽',
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(
                                      color: theme
                                          .colorScheme.onSurfaceVariant,
                                      height: 1.4,
                                    ),
                              ),
                            )
                          : const SizedBox(width: double.infinity, height: 0),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PauseResumeButton extends StatelessWidget {
  const _PauseResumeButton({required this.paused, required this.onTap});

  final bool paused;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (paused) {
      return FilledButton.tonalIcon(
        onPressed: onTap,
        icon: const Icon(Icons.play_arrow_rounded, size: 16),
        label: const Text('已暂停'),
        style: FilledButton.styleFrom(
          backgroundColor: theme.colorScheme.secondaryContainer,
          foregroundColor: theme.colorScheme.onSecondaryContainer,
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.pause_rounded, size: 16),
      label: const Text('暂停'),
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }
}