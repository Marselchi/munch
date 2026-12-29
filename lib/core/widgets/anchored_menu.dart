import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../theme/app_colors.dart';

/// Resolved layout geometry for an anchored popup menu relative to its trigger button.
@immutable
class AnchoredMenuLayout {
  final Offset offset;
  final Alignment origin;
  final bool opensAbove;
  final bool alignsEnd;

  const AnchoredMenuLayout({
    required this.offset,
    required this.origin,
    required this.opensAbove,
    required this.alignsEnd,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AnchoredMenuLayout &&
            other.offset == offset &&
            other.origin == origin &&
            other.opensAbove == opensAbove &&
            other.alignsEnd == alignsEnd;
  }

  @override
  int get hashCode => Object.hash(offset, origin, opensAbove, alignsEnd);

  @override
  String toString() =>
      'AnchoredMenuLayout(offset: $offset, origin: $origin, opensAbove: $opensAbove, alignsEnd: $alignsEnd)';
}

/// Computes the exact screen offset and animation transform origin for a menu
/// so that its expansion always propagates from the side/corner touching the
/// trigger button, even when flipped or clamped to stay inside safe bounds.
AnchoredMenuLayout computeAnchoredMenuLayout({
  required Rect buttonRect,
  required Size overlaySize,
  required Size menuSize,
  EdgeInsets safePadding = EdgeInsets.zero,
  bool preferAbove = false,
  bool preferAlignEnd = true,
  double gap = 8.0,
  double screenMargin = 8.0,
}) {
  final safeLeft = safePadding.left + screenMargin;
  final safeTop = safePadding.top + screenMargin;
  final safeRight = math.max(
    safeLeft,
    overlaySize.width - safePadding.right - screenMargin,
  );
  final safeBottom = math.max(
    safeTop,
    overlaySize.height - safePadding.bottom - screenMargin,
  );

  final maxX = math.max(safeLeft, safeRight - menuSize.width);
  final maxY = math.max(safeTop, safeBottom - menuSize.height);

  // Vertical placement
  final spaceAbove = (buttonRect.top - gap) - safeTop;
  final spaceBelow = safeBottom - (buttonRect.bottom + gap);

  final bool opensAbove;
  if (preferAbove) {
    opensAbove = menuSize.height <= spaceAbove || spaceAbove >= spaceBelow;
  } else {
    opensAbove = menuSize.height > spaceBelow && spaceAbove > spaceBelow;
  }

  final rawY = opensAbove
      ? buttonRect.top - gap - menuSize.height
      : buttonRect.bottom + gap;
  final y = rawY.clamp(safeTop, maxY).toDouble();

  // Horizontal placement
  final rawXEnd = buttonRect.right - menuSize.width;
  final rawXStart = buttonRect.left;
  final endFits = rawXEnd >= safeLeft;
  final startFits = rawXStart + menuSize.width <= safeRight;

  final bool alignsEnd;
  if (preferAlignEnd) {
    alignsEnd =
        endFits ||
        (!startFits &&
            (buttonRect.right - safeLeft) >= (safeRight - buttonRect.left));
  } else {
    alignsEnd = !startFits && endFits
        ? true
        : (!startFits &&
              (buttonRect.right - safeLeft) > (safeRight - buttonRect.left));
  }

  final rawX = alignsEnd ? rawXEnd : rawXStart;
  final x = rawX.clamp(safeLeft, maxX).toDouble();

  final menuRect = Rect.fromLTWH(x, y, menuSize.width, menuSize.height);

  // Compute transform origin from the actual placed menuRect vs buttonRect.
  // Exact edge/corner alignment yields crisp -1/+1 corners; if clamping shifted
  // the menu horizontally or forced vertical overlap, aim directly at button center.
  final double originX;
  if (menuSize.width <= 0) {
    originX = alignsEnd ? 1.0 : -1.0;
  } else if (alignsEnd && (menuRect.right - buttonRect.right).abs() <= 2.0) {
    originX = 1.0;
  } else if (!alignsEnd && (menuRect.left - buttonRect.left).abs() <= 2.0) {
    originX = -1.0;
  } else {
    final normX = ((buttonRect.center.dx - menuRect.left) / menuSize.width)
        .clamp(0.0, 1.0);
    originX = normX * 2.0 - 1.0;
  }

  final double originY;
  if (menuSize.height <= 0) {
    originY = opensAbove ? 1.0 : -1.0;
  } else if (menuRect.bottom <= buttonRect.top + 1.0) {
    originY = 1.0;
  } else if (menuRect.top >= buttonRect.bottom - 1.0) {
    originY = -1.0;
  } else {
    final normY = ((buttonRect.center.dy - menuRect.top) / menuSize.height)
        .clamp(0.0, 1.0);
    originY = normY * 2.0 - 1.0;
  }

  return AnchoredMenuLayout(
    offset: Offset(x, y),
    origin: Alignment(originX, originY),
    opensAbove: opensAbove,
    alignsEnd: alignsEnd,
  );
}

sealed class AnchoredMenuEntry<T> {
  const AnchoredMenuEntry();
}

class AnchoredMenuItem<T> extends AnchoredMenuEntry<T> {
  final T value;
  final IconData? icon;
  final String label;
  final Color? color;
  final bool enabled;

  const AnchoredMenuItem({
    required this.value,
    required this.label,
    this.icon,
    this.color,
    this.enabled = true,
  });
}

class AnchoredMenuDivider<T> extends AnchoredMenuEntry<T> {
  const AnchoredMenuDivider();
}

/// Shows a smooth floating menu anchored to [buttonRect] that expands from the
/// exact corner/side closest to the trigger button.
Future<T?> showAnchoredMenu<T>({
  required BuildContext context,
  required Rect buttonRect,
  required List<AnchoredMenuEntry<T>> entries,
  bool preferAbove = false,
  bool preferAlignEnd = true,
  double gap = 8.0,
  double minWidth = 200.0,
  double maxWidth = 280.0,
  Color? color,
  String? semanticLabel,
}) {
  final navigator = Navigator.of(context);
  final textDirection = Directionality.of(context);
  final resolvedColor =
      color ??
      Theme.of(context).popupMenuTheme.color ??
      const Color(0xFF1F222A);
  final resolvedPreferAlignEnd = textDirection == TextDirection.rtl
      ? !preferAlignEnd
      : preferAlignEnd;

  return navigator.push<T>(
    _AnchoredMenuRoute<T>(
      buttonRect: buttonRect,
      entries: entries,
      preferAbove: preferAbove,
      preferAlignEnd: resolvedPreferAlignEnd,
      gap: gap,
      minWidth: minWidth,
      maxWidth: maxWidth,
      color: resolvedColor,
      semanticLabel: semanticLabel,
    ),
  );
}

/// A button that opens an anchored popup menu whose expansion animation always
/// originates from the exact side or corner adjacent to this button.
class AnchoredMenuButton<T> extends StatefulWidget {
  final List<AnchoredMenuEntry<T>> Function(BuildContext context) itemBuilder;
  final ValueChanged<T> onSelected;
  final Widget Function(BuildContext context, bool isOpen)? childBuilder;
  final Widget? icon;
  final String? tooltip;
  final bool enabled;
  final bool preferAbove;
  final bool preferAlignEnd;
  final double gap;
  final double minWidth;
  final double maxWidth;
  final ShapeBorder customBorder;
  final ShapeBorder? openBorder;
  final Color? backgroundColor;
  final double elevation;
  final Color? shadowColor;
  final EdgeInsetsGeometry padding;

  const AnchoredMenuButton({
    super.key,
    required this.itemBuilder,
    required this.onSelected,
    this.childBuilder,
    this.icon,
    this.tooltip,
    this.enabled = true,
    this.preferAbove = false,
    this.preferAlignEnd = true,
    this.gap = 8.0,
    this.minWidth = 200.0,
    this.maxWidth = 280.0,
    this.customBorder = const CircleBorder(),
    this.openBorder,
    this.backgroundColor,
    this.elevation = 0,
    this.shadowColor,
    this.padding = const EdgeInsets.all(8),
  }) : assert(icon != null || childBuilder != null);

  @override
  State<AnchoredMenuButton<T>> createState() => _AnchoredMenuButtonState<T>();
}

class _AnchoredMenuButtonState<T> extends State<AnchoredMenuButton<T>> {
  bool _isOpen = false;

  Future<void> _openMenu() async {
    if (!widget.enabled || _isOpen) return;

    final renderObject = context.findRenderObject();
    final navigator = Navigator.of(context);
    final overlay =
        navigator.overlay?.context.findRenderObject() ??
        Overlay.of(context).context.findRenderObject();
    if (renderObject is! RenderBox || overlay is! RenderBox) return;

    final topLeft = renderObject.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight = renderObject.localToGlobal(
      renderObject.size.bottomRight(Offset.zero),
      ancestor: overlay,
    );
    final buttonRect = Rect.fromPoints(topLeft, bottomRight);
    final entries = widget.itemBuilder(context);

    setState(() => _isOpen = true);
    final selected = await showAnchoredMenu<T>(
      context: context,
      buttonRect: buttonRect,
      entries: entries,
      preferAbove: widget.preferAbove,
      preferAlignEnd: widget.preferAlignEnd,
      gap: widget.gap,
      minWidth: widget.minWidth,
      maxWidth: widget.maxWidth,
      semanticLabel: widget.tooltip,
    );

    if (mounted) {
      setState(() => _isOpen = false);
      if (selected != null) {
        widget.onSelected(selected);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.childBuilder != null
        ? widget.childBuilder!(context, _isOpen)
        : Padding(padding: widget.padding, child: widget.icon);

    Widget button;
    final activeBorder = (_isOpen && widget.openBorder != null)
        ? widget.openBorder!
        : widget.customBorder;
    if (widget.backgroundColor != null) {
      button = Material(
        color: widget.backgroundColor,
        elevation: widget.elevation,
        shadowColor: widget.shadowColor,
        animationDuration: const Duration(milliseconds: 180),
        shape: activeBorder,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: widget.enabled ? _openMenu : null,
          customBorder: activeBorder,
          child: content,
        ),
      );
    } else {
      button = Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.enabled ? _openMenu : null,
          customBorder: activeBorder,
          child: content,
        ),
      );
    }

    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }

    return button;
  }
}

double _evaluateMenuCurve(Animation<double> animation) {
  final raw = animation.value.clamp(0.0, 1.0);
  if (animation.status == AnimationStatus.reverse) {
    return Curves.easeInCubic.flipped.transform(raw);
  }
  return Curves.easeOutCubic.transform(raw);
}

class _AnchoredMenuLayoutHolder {
  AnchoredMenuLayout layout = const AnchoredMenuLayout(
    offset: Offset.zero,
    origin: Alignment.topRight,
    opensAbove: false,
    alignsEnd: true,
  );
}

class _AnchoredMenuRoute<T> extends PopupRoute<T> {
  final Rect buttonRect;
  final List<AnchoredMenuEntry<T>> entries;
  final bool preferAbove;
  final bool preferAlignEnd;
  final double gap;
  final double minWidth;
  final double maxWidth;
  final Color color;
  final String? semanticLabel;
  final _AnchoredMenuLayoutHolder _layoutHolder = _AnchoredMenuLayoutHolder();

  _AnchoredMenuRoute({
    required this.buttonRect,
    required this.entries,
    required this.preferAbove,
    required this.preferAlignEnd,
    required this.gap,
    required this.minWidth,
    required this.maxWidth,
    required this.color,
    this.semanticLabel,
  });

  @override
  Duration get transitionDuration => const Duration(milliseconds: 220);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 150);

  @override
  bool get barrierDismissible => true;

  @override
  Color get barrierColor => Colors.black.withValues(alpha: 0.24);

  @override
  String? get barrierLabel => 'Закрыть меню';

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final mediaQuery = MediaQuery.of(context);
    final overlaySize = mediaQuery.size;
    final safePadding = mediaQuery.padding + mediaQuery.viewInsets;
    final availableW = math.max(
      0.0,
      overlaySize.width - safePadding.horizontal - 16.0,
    );
    final effectiveMinW = math.min(minWidth, availableW);
    final effectiveMaxW = math.min(maxWidth, availableW);
    final effectiveMaxH = math.max(
      48.0,
      overlaySize.height - safePadding.vertical - 16.0,
    );

    final count = entries.length;
    final menuItems = <Widget>[];
    for (var i = 0; i < count; i++) {
      final entry = entries[i];
      final Widget row;
      if (entry is AnchoredMenuDivider<T>) {
        row = const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Divider(
            height: 1,
            thickness: 1,
            color: AppColors.darkCardBorder,
          ),
        );
      } else if (entry is AnchoredMenuItem<T>) {
        final effectiveColor = entry.enabled
            ? (entry.color ?? AppColors.textPrimary)
            : AppColors.textMuted;
        row = InkWell(
          onTap: entry.enabled
              ? () {
                  if (isCurrent) {
                    Navigator.of(context).pop(entry.value);
                  }
                }
              : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (entry.icon != null) ...[
                    Icon(entry.icon, size: 18, color: effectiveColor),
                    const SizedBox(width: 12),
                  ],
                  Flexible(
                    child: Text(
                      entry.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: effectiveColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      } else {
        row = const SizedBox.shrink();
      }

      menuItems.add(
        _AnchoredMenuItemReveal(
          animation: animation,
          layoutHolder: _layoutHolder,
          index: i,
          count: count,
          child: row,
        ),
      );
    }

    final menuCard = Semantics(
      role: SemanticsRole.menu,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: effectiveMinW,
          maxWidth: effectiveMaxW,
          maxHeight: effectiveMaxH,
        ),
        child: IntrinsicWidth(
          child: Material(
            color: color,
            elevation: 8,
            shadowColor: Colors.black.withValues(alpha: 0.5),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppColors.darkCardBorder, width: 1),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: menuItems,
              ),
            ),
          ),
        ),
      ),
    );

    return _AnchoredMenuBox(
      buttonRect: buttonRect,
      safePadding: safePadding,
      preferAbove: preferAbove,
      preferAlignEnd: preferAlignEnd,
      gap: gap,
      animation: animation,
      layoutHolder: _layoutHolder,
      child: menuCard,
    );
  }
}

/// Fades each menu entry using the TRUE post-layout anchor direction stored in
/// [layoutHolder] so staggered reveal always propagates from the item closest
/// to the trigger button (even when wrapped text flips the menu).
/// Returns the current paint opacity for an internal menu item reveal render
/// object (used by widget tests to verify anchor-first stagger direction).
@visibleForTesting
double? debugAnchoredMenuItemOpacity(RenderObject renderObject) {
  if (renderObject is _RenderAnchoredMenuItemReveal) {
    return renderObject.currentOpacity;
  }
  return null;
}

class _AnchoredMenuItemReveal extends SingleChildRenderObjectWidget {
  final Animation<double> animation;
  final _AnchoredMenuLayoutHolder layoutHolder;
  final int index;
  final int count;

  const _AnchoredMenuItemReveal({
    required this.animation,
    required this.layoutHolder,
    required this.index,
    required this.count,
    required Widget child,
  }) : super(child: child);

  @override
  _RenderAnchoredMenuItemReveal createRenderObject(BuildContext context) {
    return _RenderAnchoredMenuItemReveal(
      animation: animation,
      layoutHolder: layoutHolder,
      index: index,
      count: count,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderAnchoredMenuItemReveal renderObject,
  ) {
    renderObject
      ..animation = animation
      ..layoutHolder = layoutHolder
      ..index = index
      ..count = count;
  }
}

class _RenderAnchoredMenuItemReveal extends RenderProxyBox {
  Animation<double> _animation;
  _AnchoredMenuLayoutHolder _layoutHolder;
  int _index;
  int _count;

  _RenderAnchoredMenuItemReveal({
    required this._animation,
    required this._layoutHolder,
    required this._index,
    required this._count,
  });

  set animation(Animation<double> value) {
    if (_animation == value) return;
    if (attached) _animation.removeListener(markNeedsPaint);
    _animation = value;
    if (attached) _animation.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  set layoutHolder(_AnchoredMenuLayoutHolder value) {
    if (_layoutHolder == value) return;
    _layoutHolder = value;
    markNeedsPaint();
  }

  set index(int value) {
    if (_index == value) return;
    _index = value;
    markNeedsPaint();
  }

  set count(int value) {
    if (_count == value) return;
    _count = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  double get currentOpacity {
    final t = _evaluateMenuCurve(_animation);
    if (_count <= 1) return Curves.easeOut.transform(t);
    final originY = _layoutHolder.layout.origin.y;
    final double normalizedDistance;
    if (originY == 1.0) {
      normalizedDistance = (_count - 1 - _index) / (_count - 1);
    } else if (originY == -1.0) {
      normalizedDistance = _index / (_count - 1);
    } else {
      final anchorIndex = ((originY + 1.0) / 2.0) * (_count - 1);
      normalizedDistance = ((_index - anchorIndex).abs() / (_count - 1)).clamp(
        0.0,
        1.0,
      );
    }
    final start = normalizedDistance * 0.26;
    final end = math.min(1.0, start + 0.58);
    if (t <= start) return 0.0;
    if (t >= end) return 1.0;
    return Curves.easeOut.transform((t - start) / (end - start));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final opacity = currentOpacity;
    if (opacity <= 0.0) return;
    if (opacity >= 1.0) {
      context.paintChild(child, offset);
      return;
    }
    context.pushOpacity(
      offset,
      (opacity * 255).round(),
      (innerContext, innerOffset) =>
          innerContext.paintChild(child, innerOffset),
    );
  }
}

/// Positions and animates the menu card from the exact corner/side closest to
/// [buttonRect], using its real laid-out size on every frame (no flicker or
/// hardcoded offsets).
class _AnchoredMenuBox extends SingleChildRenderObjectWidget {
  final Rect buttonRect;
  final EdgeInsets safePadding;
  final bool preferAbove;
  final bool preferAlignEnd;
  final double gap;
  final Animation<double> animation;
  final _AnchoredMenuLayoutHolder layoutHolder;

  const _AnchoredMenuBox({
    required this.buttonRect,
    required this.safePadding,
    required this.preferAbove,
    required this.preferAlignEnd,
    required this.gap,
    required this.animation,
    required this.layoutHolder,
    required Widget child,
  }) : super(child: child);

  @override
  _AnchoredMenuRenderBox createRenderObject(BuildContext context) {
    return _AnchoredMenuRenderBox(
      buttonRect: buttonRect,
      safePadding: safePadding,
      preferAbove: preferAbove,
      preferAlignEnd: preferAlignEnd,
      gap: gap,
      animation: animation,
      layoutHolder: layoutHolder,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _AnchoredMenuRenderBox renderObject,
  ) {
    renderObject
      ..buttonRect = buttonRect
      ..safePadding = safePadding
      ..preferAbove = preferAbove
      ..preferAlignEnd = preferAlignEnd
      ..gap = gap
      ..animation = animation
      ..layoutHolder = layoutHolder;
  }
}

class _AnchoredMenuRenderBox extends RenderShiftedBox {
  Rect _buttonRect;
  EdgeInsets _safePadding;
  bool _preferAbove;
  bool _preferAlignEnd;
  double _gap;
  Animation<double> _animation;
  _AnchoredMenuLayoutHolder _layoutHolder;

  AnchoredMenuLayout _resolvedLayout = const AnchoredMenuLayout(
    offset: Offset.zero,
    origin: Alignment.topRight,
    opensAbove: false,
    alignsEnd: true,
  );

  AnchoredMenuLayout get resolvedLayout => _resolvedLayout;

  _AnchoredMenuRenderBox({
    required this._buttonRect,
    required this._safePadding,
    required this._preferAbove,
    required this._preferAlignEnd,
    required this._gap,
    required this._animation,
    required this._layoutHolder,
  }) : super(null);

  set buttonRect(Rect value) {
    if (_buttonRect == value) return;
    _buttonRect = value;
    markNeedsLayout();
  }

  set safePadding(EdgeInsets value) {
    if (_safePadding == value) return;
    _safePadding = value;
    markNeedsLayout();
  }

  set preferAbove(bool value) {
    if (_preferAbove == value) return;
    _preferAbove = value;
    markNeedsLayout();
  }

  set preferAlignEnd(bool value) {
    if (_preferAlignEnd == value) return;
    _preferAlignEnd = value;
    markNeedsLayout();
  }

  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  set animation(Animation<double> value) {
    if (_animation == value) return;
    if (attached) {
      _animation.removeListener(markNeedsPaint);
    }
    _animation = value;
    if (attached) {
      _animation.addListener(markNeedsPaint);
    }
    markNeedsPaint();
  }

  set layoutHolder(_AnchoredMenuLayoutHolder value) {
    if (_layoutHolder == value) return;
    _layoutHolder = value;
    _layoutHolder.layout = _resolvedLayout;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final child = this.child;
    if (child == null) return;

    final maxW = math.max(0.0, size.width - _safePadding.horizontal - 16.0);
    final maxH = math.max(0.0, size.height - _safePadding.vertical - 16.0);
    child.layout(
      BoxConstraints(maxWidth: maxW, maxHeight: maxH),
      parentUsesSize: true,
    );

    _resolvedLayout = computeAnchoredMenuLayout(
      buttonRect: _buttonRect,
      overlaySize: size,
      menuSize: child.size,
      safePadding: _safePadding,
      preferAbove: _preferAbove,
      preferAlignEnd: _preferAlignEnd,
      gap: _gap,
    );
    _layoutHolder.layout = _resolvedLayout;

    final childParentData = child.parentData! as BoxParentData;
    childParentData.offset = _resolvedLayout.offset;
  }

  Matrix4 _buildTransform({
    required Offset childOrigin,
    required Size childSize,
    required double t,
  }) {
    final scale = 0.86 + 0.14 * t;
    final double slideY;
    if (_resolvedLayout.origin.y == 1.0) {
      slideY = (1.0 - t) * 6.0;
    } else if (_resolvedLayout.origin.y == -1.0) {
      slideY = (1.0 - t) * -6.0;
    } else {
      slideY = 0.0;
    }
    final anchorLocal = _resolvedLayout.origin.alongSize(childSize);
    final pivot = childOrigin + anchorLocal;

    return Matrix4.identity()
      ..translateByDouble(pivot.dx, pivot.dy + slideY, 0.0, 1.0)
      ..scaleByDouble(scale, scale, 1.0, 1.0)
      ..translateByDouble(-pivot.dx, -pivot.dy, 0.0, 1.0);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final child = this.child;
    if (child == null) return false;

    final t = _evaluateMenuCurve(_animation);
    if (t <= 0.01) return false;

    final childParentData = child.parentData! as BoxParentData;
    if (t >= 1.0) {
      return result.addWithPaintOffset(
        offset: childParentData.offset,
        position: position,
        hitTest: (BoxHitTestResult result, Offset transformed) {
          return child.hitTest(result, position: transformed);
        },
      );
    }

    final matrix =
        _buildTransform(
          childOrigin: childParentData.offset,
          childSize: child.size,
          t: t,
        )..translateByDouble(
          childParentData.offset.dx,
          childParentData.offset.dy,
          0.0,
          1.0,
        );

    return result.addWithPaintTransform(
      transform: matrix,
      position: position,
      hitTest: (BoxHitTestResult result, Offset transformed) {
        return child.hitTest(result, position: transformed);
      },
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;

    final t = _evaluateMenuCurve(_animation);
    if (t <= 0.0) return;

    final childParentData = child.parentData! as BoxParentData;
    final childOrigin = offset + childParentData.offset;
    final alpha = ((t / 0.68).clamp(0.0, 1.0) * 255).round();

    if (t >= 1.0) {
      context.paintChild(child, childOrigin);
      return;
    }

    final matrix = _buildTransform(
      childOrigin: childOrigin,
      childSize: child.size,
      t: t,
    );

    context.pushTransform(true, Offset.zero, matrix, (
      PaintingContext innerContext,
      Offset innerOffset,
    ) {
      if (alpha >= 255) {
        innerContext.paintChild(child, childOrigin + innerOffset);
      } else {
        innerContext.pushOpacity(Offset.zero, alpha, (
          PaintingContext opacityContext,
          Offset opacityOffset,
        ) {
          opacityContext.paintChild(
            child,
            childOrigin + innerOffset + opacityOffset,
          );
        });
      }
    });
  }
}
