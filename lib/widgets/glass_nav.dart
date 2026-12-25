import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show ScrollDirection;

import '../theme.dart';
import '../ui.dart';

/// Frosted, translucent surface ("liquid glass"): blurs what is beneath it,
/// with a soft tint and a 1 px hairline so it keeps a definite edge.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blur;
  const GlassPanel({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(Radii.pill)),
    this.padding,
    this.blur = 24,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final c = AppColors.of(context);
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: borderRadius,
            color: dark ? const Color(0xB82A2520) : const Color(0xD9FAF8EF),
            border: Border.all(color: c.hairline),
          ),
          child: padding == null ? child : Padding(padding: padding!, child: child),
        ),
      ),
    );
  }
}

/// One destination of [PillNavBar] / [PillNavRail].
class PillNavItem {
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  const PillNavItem(this.label, this.icon, this.selectedIcon);
}

/// Floating frosted pill with two or three items; the selected one is a
/// filled pill (like the reference "Today | Alerts" bar).
class PillNavBar extends StatelessWidget {
  final List<PillNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  const PillNavBar({super.key, required this.items, required this.selectedIndex, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: GlassPanel(
        borderRadius: BorderRadius.circular(26),
        padding: const EdgeInsets.all(6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++)
              _PillNavButton(item: items[i], selected: i == selectedIndex, onTap: () => onSelected(i)),
          ],
        ),
      ),
    );
  }
}

class _PillNavButton extends StatelessWidget {
  final PillNavItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool vertical;
  const _PillNavButton({required this.item, required this.selected, required this.onTap, this.vertical = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final c = AppColors.of(context);
    // Phone bar: icon-only rounded squares; the selected one is a lit tile.
    if (!vertical) {
      final litBg = dark ? const Color(0xFFE9E7E4) : theme.colorScheme.primary;
      final litFg = dark ? const Color(0xFF17140F) : theme.colorScheme.onPrimary;
      return Semantics(
        button: true,
        selected: selected,
        label: item.label,
        excludeSemantics: true,
        child: Tooltip(
          message: item.label,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: selected ? litBg : (dark ? Colors.white.withValues(alpha: 0.06) : c.selected.withValues(alpha: 0.05)),
              shape: squircle(18, side: BorderSide(color: selected ? Colors.transparent : c.hairline)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: 56,
                  height: 52,
                  child: Icon(selected ? item.selectedIcon : item.icon, size: 22, color: selected ? litFg : c.muted),
                ),
              ),
            ),
          ),
        ),
      );
    }
    final fg = selected ? c.selected : c.muted;
    final fill = selected ? (dark ? Colors.white.withValues(alpha: 0.10) : c.selected.withValues(alpha: 0.10)) : Colors.transparent;
    final label = Text(
      item.label,
      maxLines: 1,
      style: theme.textTheme.labelLarge?.copyWith(
        color: fg,
        fontSize: 11.5,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
    );
    final icon = Icon(selected ? item.selectedIcon : item.icon, size: 20, color: fg);
    return Semantics(
      button: true,
      selected: selected,
      label: item.label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          customBorder: squircle(Radii.control),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(Radii.control),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(height: 4), label]),
          ),
        ),
      ),
    );
  }
}

/// Slim frosted rail for wide screens, floating at the left edge.
class PillNavRail extends StatelessWidget {
  final List<PillNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final Widget? leading;
  const PillNavRail({super.key, required this.items, required this.selectedIndex, required this.onSelected, this.leading});

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      borderRadius: BorderRadius.circular(Radii.card),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: SizedBox(
        width: 64,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[leading!, const SizedBox(height: 12)],
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: _PillNavButton(item: items[i], selected: i == selectedIndex, onTap: () => onSelected(i), vertical: true),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Phone layout: the page scrolls under a floating glass pill, which slides
/// away while scrolling down (and at the end of a page, so the last items are
/// never covered) and comes back when scrolling up.
class GlassBottomNavScaffold extends StatefulWidget {
  final Widget body;
  final Widget navigationBar;
  final int selectedIndex;
  final Color? backgroundColor;

  const GlassBottomNavScaffold({
    super.key,
    required this.body,
    required this.navigationBar,
    required this.selectedIndex,
    this.backgroundColor,
  });

  @override
  State<GlassBottomNavScaffold> createState() => _GlassBottomNavScaffoldState();
}

class _GlassBottomNavScaffoldState extends State<GlassBottomNavScaffold> {
  bool _hidden = false;

  @override
  void didUpdateWidget(GlassBottomNavScaffold old) {
    super.didUpdateWidget(old);
    if (old.selectedIndex != widget.selectedIndex) _hidden = false;
  }

  void _set(bool hidden) {
    if (hidden == _hidden) return;
    if (hidden && MediaQuery.accessibleNavigationOf(context)) return;
    setState(() => _hidden = hidden);
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return false;
    final m = n.metrics;
    if (n is UserScrollNotification) {
      if (n.direction == ScrollDirection.reverse) {
        _set(true);
      } else if (n.direction == ScrollDirection.forward) {
        _set(false);
      }
    } else if (n is ScrollUpdateNotification) {
      if (m.pixels <= m.minScrollExtent) {
        _set(false);
      } else if (m.maxScrollExtent > 0 && m.pixels >= m.maxScrollExtent - 1) {
        _set(true);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      extendBody: true,
      backgroundColor: widget.backgroundColor,
      body: NotificationListener<ScrollNotification>(onNotification: _onScroll, child: widget.body),
      bottomNavigationBar: AnimatedSlide(
        offset: _hidden ? const Offset(0, 1.6) : Offset.zero,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _hidden ? 0 : 1,
          duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 14 + bottom),
            child: NavigationBarTheme(
              data: NavigationBarTheme.of(context).copyWith(backgroundColor: Colors.transparent),
              child: widget.navigationBar,
            ),
          ),
        ),
      ),
    );
  }
}

/// Wide layout: a slim glass rail floating over the left edge of the page.
class GlassRailLayout extends StatelessWidget {
  final Widget rail;
  final Widget body;
  final double bodyInset;
  final Color? backgroundColor;
  const GlassRailLayout({super.key, required this.rail, required this.body, this.bodyInset = 96, this.backgroundColor});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: Stack(
        children: [
          Positioned.fill(left: bodyInset, child: SafeArea(left: false, child: body)),
          Positioned(
            left: 14,
            top: 0,
            bottom: 0,
            child: SafeArea(right: false, child: Center(child: rail)),
          ),
        ],
      ),
    );
  }
}
