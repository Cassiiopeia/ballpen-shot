// AOT 하네스용 dart:ui 대체: 분석 경로·평가 도구가 쓰는 Offset, Size, clampDouble, lerpDouble (dart:ui 와 같은 double 연산)
import 'dart:math' as math;

class Offset {
  const Offset(this.dx, this.dy);
  final double dx;
  final double dy;
  static const Offset zero = Offset(0.0, 0.0);
  static const Offset infinite = Offset(double.infinity, double.infinity);
  double get distance => math.sqrt(dx * dx + dy * dy);
  double get distanceSquared => dx * dx + dy * dy;
  double get direction => math.atan2(dy, dx);
  bool get isFinite => dx.isFinite && dy.isFinite;
  Offset scale(double scaleX, double scaleY) => Offset(dx * scaleX, dy * scaleY);
  Offset translate(double translateX, double translateY) => Offset(dx + translateX, dy + translateY);
  Offset operator -() => Offset(-dx, -dy);
  Offset operator -(Offset other) => Offset(dx - other.dx, dy - other.dy);
  Offset operator +(Offset other) => Offset(dx + other.dx, dy + other.dy);
  Offset operator *(double operand) => Offset(dx * operand, dy * operand);
  Offset operator /(double operand) => Offset(dx / operand, dy / operand);
  static Offset? lerp(Offset? a, Offset? b, double t) {
    if (b == null) {
      if (a == null) return null;
      return a * (1.0 - t);
    }
    if (a == null) return b * t;
    return Offset(_lerp(a.dx, b.dx, t), _lerp(a.dy, b.dy, t));
  }
  static double _lerp(double a, double b, double t) => a * (1.0 - t) + b * t;
  @override
  bool operator ==(Object other) => other is Offset && other.dx == dx && other.dy == dy;
  @override
  int get hashCode => Object.hash(dx, dy);
  @override
  String toString() => 'Offset(${dx.toStringAsFixed(1)}, ${dy.toStringAsFixed(1)})';
}

class Size {
  const Size(this.width, this.height);
  final double width;
  final double height;
  bool get isEmpty => width <= 0.0 || height <= 0.0;
}

double clampDouble(double x, double min, double max) {
  if (x < min) return min;
  if (x > max) return max;
  if (x.isNaN) return max;
  return x;
}

double? lerpDouble(num? a, num? b, double t) {
  if (a == b || (a?.isNaN ?? false) && (b?.isNaN ?? false)) return a?.toDouble();
  a ??= 0.0;
  b ??= 0.0;
  return a * (1.0 - t) + b * t;
}
