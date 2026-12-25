import 'dart:math' as math;

import '../theme.dart';
import '../ui.dart';
import 'glow.dart';

/// Width at which the layout switches to rail + centred column.
const wideBreakpoint = 900.0;
const readingWidth = 720.0;

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= wideBreakpoint;

/// Centres content in a column of at most [maxWidth].
class CenteredColumn extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const CenteredColumn({super.key, required this.child, this.maxWidth = readingWidth});

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

/// Horizontal page padding that grows a little on bigger screens.
EdgeInsets pagePadding(BuildContext context) {
  final w = MediaQuery.sizeOf(context).width;
  return EdgeInsets.symmetric(horizontal: w < 420 ? 20 : 28);
}

/// Space under the last item of a scrolling page. The floating bottom bar
/// slides away at the end of a page, so no room is kept for it, except with a
/// screen reader on, when the bar always stays.
double pageEndSpace(BuildContext context) {
  final barStays = !isWide(context) && MediaQuery.accessibleNavigationOf(context);
  return (barStays ? 104 : 24) + MediaQuery.viewPaddingOf(context).bottom;
}

/// Section heading: one size and weight on every screen.
class SectionLabel extends StatelessWidget {
  final String text;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;
  const SectionLabel(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.only(top: 28, bottom: 10)});

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      );
}

/// Small pill label with a hairline outline (filled when [color] is given).
class Pill extends StatelessWidget {
  final String text;
  final Color? color;
  final IconData? icon;
  final Color? foreground;
  const Pill(this.text, {super.key, this.color, this.icon, this.foreground});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fg = foreground ?? Theme.of(context).colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(Radii.tag),
        border: Border.all(color: color == null ? c.hairline : Colors.transparent),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 5)],
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  @override
  Widget build(BuildContext context) {
    final muted = AppColors.of(context).muted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 28, color: muted),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 23), textAlign: TextAlign.center),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, style: TextStyle(color: muted, height: 1.5), textAlign: TextAlign.center),
          ],
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// Frosted card: large radius, hairline border, no shadow.
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final VoidCallback? onTap;
  const SoftCard({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.color, this.onTap});

  @override
  Widget build(BuildContext context) => Card(
        color: color ?? AppColors.of(context).glass,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      );
}

/// 1 px divider in the hairline colour.
class Hairline extends StatelessWidget {
  final double indent;
  const Hairline({super.key, this.indent = 0});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(left: indent),
        child: SizedBox(height: 1, child: ColoredBox(color: AppColors.of(context).hairline)),
      );
}

/// Thin rounded progress line.
class ThinBar extends StatelessWidget {
  final double value;
  final Color? color;
  final double height;
  const ThinBar({super.key, required this.value, this.color, this.height = 3});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        color: color ?? c.warm,
        backgroundColor: c.sunken,
      ),
    );
  }
}

/// Pill segmented toggle: 1 px outline track, the selected item is a filled
/// pill. Items share the width when [expand] is true.
class PillToggle<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final bool expand;
  final bool dots;
  /// Smaller, for a settings row's trailing slot.
  final bool compact;
  const PillToggle({super.key, required this.items, required this.value, required this.onChanged, this.expand = true, this.dots = false, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final c = AppColors.of(context);
    final dotColors = [c.warm, c.cool, c.muted];
    Widget item(int i) {
      final (v, label) = items[i];
      final sel = v == value;
      final fg = sel ? theme.colorScheme.onSurface : c.muted;
      final child = Semantics(
        button: true,
        selected: sel,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.control - 3),
            onTap: () => onChanged(v),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              height: compact ? 28 : 36,
              padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14),
              decoration: BoxDecoration(
                color: sel ? (dark ? Colors.white.withValues(alpha: 0.12) : theme.colorScheme.surface) : Colors.transparent,
                borderRadius: BorderRadius.circular(Radii.control - 3),
                boxShadow: sel && !dark ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))] : null,
              ),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (dots) ...[
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: dotColors[i % dotColors.length], shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(color: fg, fontSize: compact ? 12.5 : null, fontWeight: sel ? FontWeight.w600 : FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      return expand ? Expanded(child: child) : child;
    }

    return Container(
      padding: EdgeInsets.all(compact ? 2 : 3),
      decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.control)),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [for (var i = 0; i < items.length; i++) item(i)],
      ),
    );
  }
}

/// Circular icon button with a hairline ring (like the reference's search).
class RingIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final double size;
  final bool active;
  const RingIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.size = 42, this.active = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: active ? (dark ? Colors.white.withValues(alpha: 0.10) : c.selected.withValues(alpha: 0.10)) : c.glass,
          shape: squircle(Radii.control, side: BorderSide(color: c.hairline)),
          child: InkWell(
            customBorder: squircle(Radii.control),
            onTap: onPressed,
            child: SizedBox(
              width: size,
              height: size,
              child: Icon(icon, size: 20, color: active && !dark ? c.selected : theme.colorScheme.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}

/// Thin ring gauge (stroke 3-4) with a centred child.
class RingGauge extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Color? color;
  final Widget? child;
  const RingGauge({super.key, required this.value, this.size = 64, this.stroke = 3.5, this.color, this.child});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GaugePainter(value.clamp(0.0, 1.0), color ?? c.warm, c.sunken, stroke),
        child: Center(child: child),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  final Color color;
  final Color track;
  final double stroke;
  _GaugePainter(this.value, this.color, this.track, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(stroke / 2);
    canvas.drawArc(r, 0, math.pi * 2, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track);
    if (value <= 0) return;
    canvas.drawArc(r, -math.pi / 2, math.pi * 2 * value, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = color);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter old) => old.value != value || old.color != color || old.track != track;
}

/// Tiny rising bars (like the reference's signal bars). [values] are 0..1;
/// older bars are warm, the newest cool.
class TinyBars extends StatelessWidget {
  final List<double> values;
  final double height;
  const TinyBars({super.key, required this.values, this.height = 30});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SizedBox(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Container(
              width: 5,
              height: math.max(5, height * values[i].clamp(0.0, 1.0)),
              decoration: BoxDecoration(
                color: values[i] <= 0
                    ? c.sunken
                    : (i >= values.length - 3 ? c.cool : c.warm).withValues(alpha: 0.55 + 0.45 * values[i].clamp(0.0, 1.0)),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String plural(int n, String word, [String? many]) => '$n ${n == 1 ? word : (many ?? '${word}s')}';

/// Spacing scale used by every screen: 4 · 8 · 12 · 16 · 24 · 32.
class Space {
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 12.0;
  static const l = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

/// A white card holding rows, split by inset hairlines (settings style).
class GroupCard extends StatelessWidget {
  final List<Widget> children;
  final double dividerIndent;
  const GroupCard({super.key, required this.children, this.dividerIndent = 16});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(Hairline(indent: dividerIndent));
      items.add(children[i]);
    }
    return Material(
      color: Theme.of(context).colorScheme.surface,
      shape: squircle(Radii.card, side: BorderSide(color: c.hairline)),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: items),
    );
  }
}

/// Square icon badge on a soft tint: the one leading shape for list rows.
class IconBadge extends StatelessWidget {
  final IconData? icon;
  final String? text;
  final Color? color;
  final double size;
  const IconBadge({super.key, this.icon, this.text, this.color, this.size = 36});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fg = color ?? Theme.of(context).colorScheme.onSurface;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color == null ? c.sunken : fg.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: icon != null
          ? Icon(icon, size: size * 0.52, color: fg)
          : Text(text ?? '',
              style: TextStyle(fontSize: size * 0.36, fontWeight: FontWeight.w600, color: fg, fontFeatures: const [FontFeature.tabularFigures()])),
    );
  }
}

/// One list row: badge, title, optional subtitle, trailing.
class RowTile extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool dim;
  const RowTile({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            height: 1.3,
                            fontWeight: FontWeight.w500,
                            color: dim ? c.muted : theme.colorScheme.onSurface)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: TextStyle(fontSize: 13, height: 1.3, color: c.muted)),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 10), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Small figure with a caption under it, for stat rows.
class StatCell extends StatelessWidget {
  final String value;
  final String label;
  final Color? color;
  const StatCell({super.key, required this.value, required this.label, this.color});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            style: TextStyle(
                fontSize: 24,
                height: 1.1,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.5,
                color: color ?? Theme.of(context).colorScheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12.5, color: c.muted)),
      ],
    );
  }
}

/// A TabBar kept in the reading column on wide screens.
PreferredSizeWidget centeredTabBar(List<Widget> tabs) => PreferredSize(
      preferredSize: const Size.fromHeight(56),
      child: CenteredColumn(child: SegmentedTabs(tabs: tabs)),
    );

/// TabBar drawn as a segmented control: equal segments on a sunken track,
/// the chosen one a raised white pill.
class SegmentedTabs extends StatelessWidget {
  final List<Widget> tabs;
  const SegmentedTabs({super.key, required this.tabs});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Padding(
      padding: EdgeInsets.fromLTRB(pagePadding(context).left, 4, pagePadding(context).right, 10),
      child: Container(
        height: 42,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.control)),
        child: TabBar(
          tabs: tabs,
          dividerHeight: 0,
          indicatorSize: TabBarIndicatorSize.tab,
          labelPadding: EdgeInsets.zero,
          splashBorderRadius: BorderRadius.circular(Radii.control - 3),
          indicator: BoxDecoration(
            color: dark ? Colors.white.withValues(alpha: 0.12) : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(Radii.control - 3),
            boxShadow: dark ? null : [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))],
          ),
          labelColor: theme.colorScheme.onSurface,
          unselectedLabelColor: c.muted,
          labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}

/// Page title block shared by the three tabs: optional small line above,
/// a 30-px title and round action buttons on the right.
class PageHeader extends StatelessWidget {
  final String title;
  final String? overline;
  final List<Widget> actions;
  const PageHeader(this.title, {super.key, this.overline, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (overline != null) ...[
                Text(overline!, style: TextStyle(fontSize: 13, color: c.muted, fontWeight: FontWeight.w500)),
                const SizedBox(height: 2),
              ],
              Semantics(
                header: true,
                child: Text(title,
                    style: TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: theme.colorScheme.onSurface)),
              ),
            ],
          ),
        ),
        for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), actions[i]],
      ],
    );
  }
}

/// A compact tappable card with an icon badge and a title, used in rows of
/// equal tools (Timed session, Flashcards).
class ToolCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? value;
  final Color? color;
  final VoidCallback onTap;
  const ToolCard({super.key, required this.icon, required this.title, this.value, this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    return Material(
      color: theme.colorScheme.surface,
      shape: squircle(Radii.card, side: BorderSide(color: c.hairline)),
      child: InkWell(
        customBorder: squircle(Radii.card),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 11, 10, 11),
          child: Row(
            children: [
              IconBadge(icon: icon, color: color ?? c.warm, size: 30),
              const SizedBox(width: 9),
              Expanded(
                child: Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface)),
              ),
              if (value != null)
                Text(value!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared look for filter chips and dropdown chips: hairline box, warm tint
/// when active.
BoxDecoration chipDecoration(BuildContext context, bool active) {
  final c = AppColors.of(context);
  return BoxDecoration(
    color: active ? c.warm.withValues(alpha: 0.12) : Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(Radii.control),
    border: Border.all(color: active ? c.warm.withValues(alpha: 0.45) : c.hairline),
  );
}

/// Settings row: icon badge, title and optional subtitle, a trailing
/// control, and an optional control underneath aligned with the title.
class SettingBlock extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? child;
  final VoidCallback? onTap;
  final Color? color;
  const SettingBlock({super.key, required this.icon, required this.title, this.subtitle, this.trailing, this.child, this.onTap, this.color});

  static const indent = 14.0 + 26 + 12;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 7, 12, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: Row(
                children: [
                  _SettingIcon(icon: icon, color: color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, style: TextStyle(fontSize: 14, height: 1.25, fontWeight: FontWeight.w500, color: theme.colorScheme.onSurface)),
                        if (subtitle != null) ...[
                          Text(subtitle!, style: TextStyle(fontSize: 12, height: 1.25, color: c.muted)),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: 10), trailing!],
                ],
              ),
            ),
            if (child != null) Padding(padding: const EdgeInsets.only(left: indent - 14, top: 6), child: child),
          ],
        ),
      ),
    );
  }
}

/// A heading and a GroupCard: one settings group. Each group gets its own
/// glow colour, which tints the icon tiles of its rows.
class SettingsGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const SettingsGroup(this.title, {super.key, required this.children});

  static Glow glowFor(String title) => switch (title) {
        'Appearance' => Glow.ember,
        'Study' => Glow.amber,
        'Read aloud' => Glow.violet,
        'Practice' => Glow.teal,
        'Focus' => Glow.indigo,
        'Study calls' => Glow.emerald,
        'Data' => Glow.slate,
        _ => Glow.blue,
      };

  @override
  Widget build(BuildContext context) => _GroupGlow(
        glow: glowFor(title),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [SectionLabel(title, padding: const EdgeInsets.only(top: 16, bottom: 6)), GroupCard(dividerIndent: SettingBlock.indent, children: children)],
        ),
      );
}

class _GroupGlow extends InheritedWidget {
  final Glow glow;
  const _GroupGlow({required this.glow, required super.child});
  @override
  bool updateShouldNotify(_GroupGlow old) => old.glow.base != glow.base;
}

/// Settings row icon: a small gradient tile with a white icon inside a
/// settings group, or the plain badge elsewhere. A row with its own colour
/// (like Reset) keeps the plain tinted badge.
class _SettingIcon extends StatelessWidget {
  final IconData icon;
  final Color? color;
  const _SettingIcon({required this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final g = context.dependOnInheritedWidgetOfExactType<_GroupGlow>()?.glow;
    if (g == null || color != null) return IconBadge(icon: icon, size: 26, color: color);
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        shape: squircle(8),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [g.base, g.deep]),
      ),
      child: Icon(icon, size: 14, color: Colors.white),
    );
  }
}

/// Chip for filters and multi-choice options, same box as the dropdowns.
class SelectChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;
  const SelectChip({super.key, required this.label, this.icon, required this.selected, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final enabled = onTap != null;
    final fg = selected ? c.warmText : theme.colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.control),
            onTap: onTap,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: chipDecoration(context, selected),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null || selected) ...[
                    Icon(icon ?? Icons.check_rounded, size: 16, color: selected ? c.warmText : c.muted),
                    const SizedBox(width: 6),
                  ],
                  Text(label, style: TextStyle(fontSize: 13.5, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A card with its bottom-right corner cut away to seat one action button,
/// the shape from the Learning Platform reference. [child] fills the card;
/// keep its bottom row clear of the notch ([notch] wide, [notchHeight] high).
class NotchedCard extends StatelessWidget {
  final Widget child;
  final Widget action;
  final Color color;
  final Gradient? gradient;
  final double notch;
  final double notchHeight;
  final double gap;
  const NotchedCard({
    super.key,
    required this.child,
    required this.action,
    required this.color,
    this.gradient,
    this.notch = 128,
    this.notchHeight = 56,
    this.gap = 6,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ClipPath(
          clipper: _NotchClipper(notch, notchHeight),
          child: DecoratedBox(decoration: BoxDecoration(color: color, gradient: gradient), child: child),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          width: notch - gap,
          height: notchHeight - gap,
          child: action,
        ),
      ],
    );
  }
}

class _NotchClipper extends CustomClipper<Path> {
  final double nw, nh;
  const _NotchClipper(this.nw, this.nh);

  @override
  Path getClip(Size s) {
    const r = Radii.card, rc = 16.0, rq = 14.0;
    final w = s.width, h = s.height;
    return Path()
      ..moveTo(r, 0)
      ..lineTo(w - r, 0)
      ..arcToPoint(Offset(w, r), radius: const Radius.circular(r))
      ..lineTo(w, h - nh - rc)
      ..arcToPoint(Offset(w - rc, h - nh), radius: const Radius.circular(rc))
      ..lineTo(w - nw + rq, h - nh)
      ..arcToPoint(Offset(w - nw, h - nh + rq), radius: const Radius.circular(rq), clockwise: false)
      ..lineTo(w - nw, h - rc)
      ..arcToPoint(Offset(w - nw - rc, h), radius: const Radius.circular(rc))
      ..lineTo(r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..close();
  }

  @override
  bool shouldReclip(_NotchClipper old) => old.nw != nw || old.nh != nh;
}


/// A small pill that shows the current choice and opens a menu of the
/// others: keeps a settings row to one line.
class ValueMenu<T> extends StatelessWidget {
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T>? onChanged;
  final String tooltip;
  const ValueMenu({super.key, required this.items, required this.value, required this.onChanged, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    final label = items.firstWhere((e) => e.$1 == value, orElse: () => items.first).$2;
    final enabled = onChanged != null;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: PopupMenuButton<T>(
        tooltip: tooltip,
        enabled: enabled,
        initialValue: value,
        onSelected: (v) => onChanged?.call(v),
        position: PopupMenuPosition.under,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        itemBuilder: (_) => [
          for (final (v, l) in items)
            PopupMenuItem<T>(
              value: v,
              height: 40,
              child: Row(children: [
                Expanded(child: Text(l)),
                if (v == value) Icon(Icons.check_rounded, size: 18, color: c.warmText),
              ]),
            ),
        ],
        child: Container(
          height: 30,
          padding: const EdgeInsets.only(left: 12, right: 6),
          decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.control)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 2),
            Icon(Icons.unfold_more_rounded, size: 16, color: c.muted),
          ]),
        ),
      ),
    );
  }
}


/// "−  value  +" in one small pill, for a number setting on one line.
class MiniStepper extends StatelessWidget {
  final String label;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  final String minusTip;
  final String plusTip;
  final VoidCallback? onLabelTap;
  const MiniStepper({super.key, required this.label, this.onMinus, this.onPlus, required this.minusTip, required this.plusTip, this.onLabelTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = AppColors.of(context);
    Widget btn(IconData i, String tip, VoidCallback? f) => IconButton(
          tooltip: tip,
          onPressed: f,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 34, height: 30),
          padding: EdgeInsets.zero,
          iconSize: 16,
          icon: Icon(i),
        );
    return Container(
      height: 30,
      decoration: BoxDecoration(color: c.sunken, borderRadius: BorderRadius.circular(Radii.control)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        btn(Icons.remove_rounded, minusTip, onMinus),
        GestureDetector(
          onTap: onLabelTap,
          child: SizedBox(
            width: 48,
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: theme.colorScheme.onSurface, fontFeatures: const [FontFeature.tabularFigures()])),
          ),
        ),
        btn(Icons.add_rounded, plusTip, onPlus),
      ]),
    );
  }
}
