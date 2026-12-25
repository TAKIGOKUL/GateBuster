import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Scales its whole child (text, code, tables, spacing, chips, icons) by
/// [scale] and reflows it: the child is laid out at `width / scale` and then
/// painted larger, so a zoomed page still fits the screen width and only
/// grows in height. Hit testing and scrolling-into-view go through the
/// transform, so everything inside stays interactive.
class ReflowZoom extends SingleChildRenderObjectWidget {
  final double scale;
  const ReflowZoom({super.key, required this.scale, super.child});

  @override
  RenderReflowZoom createRenderObject(BuildContext context) => RenderReflowZoom(scale);

  @override
  void updateRenderObject(BuildContext context, RenderReflowZoom renderObject) => renderObject.scale = scale;
}

class RenderReflowZoom extends RenderProxyBox {
  RenderReflowZoom(this._scale);

  double _scale;
  double get scale => _scale;
  set scale(double v) {
    if (v == _scale || v <= 0) return;
    _scale = v;
    markNeedsLayout();
  }

  Matrix4 get _transform => Matrix4.diagonal3Values(_scale, _scale, 1);

  BoxConstraints _inner(BoxConstraints c) => BoxConstraints(
        minWidth: c.minWidth / _scale,
        maxWidth: c.maxWidth / _scale,
        minHeight: c.minHeight / _scale,
        maxHeight: c.maxHeight / _scale,
      );

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final c = child;
    if (c == null) return constraints.smallest;
    return constraints.constrain(c.getDryLayout(_inner(constraints)) * _scale);
  }

  @override
  void performLayout() {
    final c = child;
    if (c == null) {
      size = constraints.smallest;
      return;
    }
    c.layout(_inner(constraints), parentUsesSize: true);
    size = constraints.constrain(c.size * _scale);
  }

  @override
  double computeMinIntrinsicWidth(double height) => (child?.getMinIntrinsicWidth(height / _scale) ?? 0) * _scale;

  @override
  double computeMaxIntrinsicWidth(double height) => (child?.getMaxIntrinsicWidth(height / _scale) ?? 0) * _scale;

  @override
  double computeMinIntrinsicHeight(double width) => (child?.getMinIntrinsicHeight(width / _scale) ?? 0) * _scale;

  @override
  double computeMaxIntrinsicHeight(double width) => (child?.getMaxIntrinsicHeight(width / _scale) ?? 0) * _scale;

  @override
  void paint(PaintingContext context, Offset offset) {
    final c = child;
    if (c == null) return;
    if (_scale == 1) {
      layer = null;
      context.paintChild(c, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transform,
      (ctx, o) => ctx.paintChild(c, o),
      oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
    );
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final c = child;
    if (c == null) return false;
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (r, p) => c.hitTest(r, position: p),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }
}
