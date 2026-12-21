// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../common/design/tokens.dart';

enum RfChipTone { neutral, success, warning, danger }

/// RF Mobile status chip (`KitStatusChip`): 4dp radius, semantic tint fill,
/// hairline strong border on neutral tone only.
class RfStatusChip extends StatelessWidget {
  const RfStatusChip({
    super.key,
    required this.label,
    this.tone = RfChipTone.neutral,
    this.icon,
  });

  final String label;
  final RfChipTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color? edge) = switch (tone) {
      RfChipTone.success => (Fx.successBg, Fx.success, null),
      RfChipTone.warning => (Fx.warningBg, Fx.warning, null),
      RfChipTone.danger => (Fx.dangerBg, Fx.danger, null),
      RfChipTone.neutral => (Fx.bgSurfaceSubtle, Fx.fgPrimary, Fx.lineStrong),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: FxSpace.x2, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(FxRadius.xs),
        border: edge != null ? Border.all(color: edge, width: 1) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: FxText.caption.copyWith(
              color: fg,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// RF Mobile `KitIconTile`: 30×30 subtle tile with 6dp radius.
class RfIconTile extends StatelessWidget {
  const RfIconTile({
    super.key,
    required this.icon,
    this.color,
    this.active = false,
  });

  final IconData icon;
  final Color? color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: active ? Fx.bgSelected : Fx.bgSurfaceSubtle,
        borderRadius: BorderRadius.circular(FxRadius.sm),
        border: active
            ? Border.all(color: Fx.brand.withValues(alpha: 0.18), width: 1)
            : null,
      ),
      child: Icon(
        icon,
        size: 18,
        color: color ?? (active ? Fx.brand : Fx.fgSecondary),
      ),
    );
  }
}

/// RF Mobile `KitSheet` grabber handle (36×5dp pill in `lineStrong`).
class RfSheetGrabber extends StatelessWidget {
  const RfSheetGrabber({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: FxSpace.x2, bottom: FxSpace.x3),
        width: 36,
        height: 5,
        decoration: BoxDecoration(
          color: Fx.lineStrong,
          borderRadius: BorderRadius.circular(FxRadius.pill),
        ),
      ),
    );
  }
}

/// RF Mobile `KitEmpty` centered empty state.
class RfEmptyState extends StatelessWidget {
  const RfEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(FxSpace.x8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 340),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Fx.bgSurfaceSubtle,
                  borderRadius: BorderRadius.circular(FxRadius.md),
                ),
                child: Icon(icon, size: 24, color: Fx.fgSecondary),
              ),
              const SizedBox(height: FxSpace.x4),
              Text(title, textAlign: TextAlign.center, style: FxText.heading),
              if (body != null) ...[
                const SizedBox(height: FxSpace.x2),
                Text(
                  body!,
                  textAlign: TextAlign.center,
                  style: FxText.caption,
                ),
              ],
              if (action != null) ...[
                const SizedBox(height: FxSpace.x6),
                action!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class RfTabItem {
  final IconData icon;
  final String label;
  const RfTabItem({required this.icon, required this.label});
}

/// RF Mobile floating translucent capsule tab bar (`KitTabBar`).
class RfFloatingTabBar extends StatelessWidget {
  const RfFloatingTabBar({
    super.key,
    required this.currentIndex,
    required this.onSelect,
    required this.items,
  });

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final List<RfTabItem> items;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final dur = reduceMotion ? Duration.zero : FxMotion.tab;
    final isDark = Fx.isDark;
    final barBg = isDark
        ? Fx.bgSurfaceSubtle.withValues(alpha: 0.92)
        : Fx.bgSurface.withValues(alpha: 0.90);
    final activePillFill =
        Fx.brand.withValues(alpha: isDark ? 0.14 : 0.09);
    final activePillBorder =
        Fx.brand.withValues(alpha: isDark ? 0.22 : 0.15);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(FxSpace.x5, FxSpace.x2, FxSpace.x5, FxSpace.x3),
        child: Container(
          height: 60,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: barBg,
            borderRadius: BorderRadius.circular(FxRadius.tabCapsule),
            border: Border.all(
              color: Fx.border.withValues(alpha: 0.85),
              width: 0.75,
            ),
            boxShadow: [
              BoxShadow(
                color: Fx.shadow.withValues(alpha: isDark ? 0.36 : 0.10),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              for (int i = 0; i < items.length; i++)
                Expanded(
                  child: Semantics(
                    selected: i == currentIndex,
                    button: true,
                    label: items[i].label,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onSelect(i),
                      child: AnimatedContainer(
                        duration: dur,
                        curve: Curves.easeOut,
                        decoration: BoxDecoration(
                          color: i == currentIndex
                              ? activePillFill
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(
                            color: i == currentIndex
                                ? activePillBorder
                                : Colors.transparent,
                            width: 0.75,
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              items[i].icon,
                              size: 20,
                              color: i == currentIndex
                                  ? Fx.brand
                                  : Fx.fgSecondary.withValues(alpha: 0.78),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              items[i].label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: FxText.micro.copyWith(
                                fontWeight: i == currentIndex
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: i == currentIndex
                                    ? Fx.brand
                                    : Fx.fgSecondary.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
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

/// Forces LTR layout for technical monospace codes (IPs, pubkeys, tokens, URLs)
/// even when the surrounding UI is Arabic RTL.
class LtrCode extends StatelessWidget {
  const LtrCode(this.text, {super.key, this.style, this.textAlign});

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(text, style: style ?? FxText.mono, textAlign: textAlign),
    );
  }
}
