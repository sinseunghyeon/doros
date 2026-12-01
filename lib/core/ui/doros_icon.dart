import 'package:flutter/material.dart';

import '../../app/theme/doros_theme.dart';

part 'doros_icons.g.dart';

/// 아이콘 조각을 칠하는 색: 없음 / 글자색(currentColor) / 화면 배경(var(--bg))
enum DorosIconPaint { none, current, bg }

enum _Kind { path, circle, rect }

/// SVG 한 조각 (path · circle · rect). 좌표는 24 격자.
@immutable
class DorosIconShape {
  const DorosIconShape.path(this.d,
      {required this.fill, required this.stroke, required this.strokeWidth})
      : _kind = _Kind.path,
        _cx = 0,
        _cy = 0,
        _r = 0,
        _w = 0,
        _h = 0,
        _rx = 0;
  const DorosIconShape.circle(double cx, double cy, double r,
      {required this.fill, required this.stroke, required this.strokeWidth})
      : _kind = _Kind.circle,
        d = '',
        _cx = cx,
        _cy = cy,
        _r = r,
        _w = 0,
        _h = 0,
        _rx = 0;
  const DorosIconShape.rect(double x, double y, double w, double h, double rx,
      {required this.fill, required this.stroke, required this.strokeWidth})
      : _kind = _Kind.rect,
        d = '',
        _cx = x,
        _cy = y,
        _r = 0,
        _w = w,
        _h = h,
        _rx = rx;

  final _Kind _kind;
  final String d;
  final DorosIconPaint fill;
  final DorosIconPaint stroke;
  final double strokeWidth;
  final double _cx, _cy, _r, _w, _h, _rx;

  Path toPath() => switch (_kind) {
        _Kind.path => parseSvgPath(d),
        _Kind.circle => Path()
          ..addOval(Rect.fromCircle(center: Offset(_cx, _cy), radius: _r)),
        _Kind.rect => Path()
          ..addRRect(
              RRect.fromRectXY(Rect.fromLTWH(_cx, _cy, _w, _h), _rx, _rx)),
      };
}

/// 디자인 아이콘 하나 (assets/icons/<group>/<name>.svg 에서 생성)
@immutable
class DorosIconData {
  const DorosIconData(this.name, this.shapes);
  final String name;
  final List<DorosIconShape> shapes;
}

/// 디자인 아이콘 위젯. 크기에 비례해 선 굵기도 같이 커진다(SVG viewBox 와 같음).
/// [color] 없으면 IconTheme → 글자색, [background] 없으면 화면 배경(bg).
class DorosIcon extends StatelessWidget {
  const DorosIcon(this.icon,
      {super.key, this.size, this.color, this.background, this.semanticLabel});

  final DorosIconData icon;
  final double? size;
  final Color? color;
  final Color? background;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final it = IconTheme.of(context);
    final s = size ?? it.size ?? 24;
    final col = color ?? it.color ?? context.doros.text;
    final bg = background ?? context.doros.bg;
    final opacity = it.opacity ?? 1;
    Widget w = SizedBox(
      width: s,
      height: s,
      child: CustomPaint(
          painter: _DorosIconPainter(icon,
              opacity < 1 ? col.withValues(alpha: col.a * opacity) : col, bg)),
    );
    if (semanticLabel != null) {
      w = Semantics(label: semanticLabel, child: ExcludeSemantics(child: w));
    } else {
      w = ExcludeSemantics(child: w);
    }
    return w;
  }
}

final _pathCache = <DorosIconShape, Path>{};

class _DorosIconPainter extends CustomPainter {
  _DorosIconPainter(this.icon, this.color, this.bg);
  final DorosIconData icon;
  final Color color;
  final Color bg;

  Color? _c(DorosIconPaint p) => switch (p) {
        DorosIconPaint.none => null,
        DorosIconPaint.current => color,
        DorosIconPaint.bg => bg,
      };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    for (final s in icon.shapes) {
      final path = _pathCache.putIfAbsent(s, s.toPath);
      final f = _c(s.fill);
      if (f != null) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.fill
              ..isAntiAlias = true
              ..color = f);
      }
      final st = _c(s.stroke);
      if (st != null) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..isAntiAlias = true
              ..strokeWidth = s.strokeWidth
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = st);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DorosIconPainter old) =>
      old.icon != icon || old.color != color || old.bg != bg;
}

/// SVG path 데이터 (M L H V C S Q T A Z, 대·소문자) → [Path]
Path parseSvgPath(String d) {
  final tokens = RegExp(
          r'[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();
  final p = Path();
  var i = 0;
  var cmd = 'M';
  var x = 0.0, y = 0.0, sx = 0.0, sy = 0.0;
  double? lcx, lcy; // 마지막 제어점 (S/T)
  String prev = '';
  bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
  double nx() => double.parse(tokens[i++]);
  bool flag() {
    // 압축된 플래그("011")도 한 글자씩 읽는다
    final t = tokens[i];
    if (t.length > 1 &&
        (t.startsWith('0') || t.startsWith('1')) &&
        !t.contains('.')) {
      tokens[i] = t.substring(1);
      return t[0] == '1';
    }
    i++;
    return double.parse(t) != 0;
  }

  while (i < tokens.length) {
    if (isCmd(tokens[i])) cmd = tokens[i++];
    final rel = cmd == cmd.toLowerCase();
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + nx();
        y = oy + nx();
        p.moveTo(x, y);
        sx = x;
        sy = y;
        cmd = rel ? 'l' : 'L';
        lcx = null;
      case 'L':
        x = ox + nx();
        y = oy + nx();
        p.lineTo(x, y);
        lcx = null;
      case 'H':
        x = ox + nx();
        p.lineTo(x, y);
        lcx = null;
      case 'V':
        y = oy + nx();
        p.lineTo(x, y);
        lcx = null;
      case 'C':
        final x1 = ox + nx(), y1 = oy + nx();
        final x2 = ox + nx(), y2 = oy + nx();
        x = ox + nx();
        y = oy + nx();
        p.cubicTo(x1, y1, x2, y2, x, y);
        lcx = x2;
        lcy = y2;
      case 'S':
        final rx1 =
            (prev == 'C' || prev == 'S') && lcx != null ? 2 * x - lcx : x;
        final ry1 =
            (prev == 'C' || prev == 'S') && lcy != null ? 2 * y - lcy : y;
        final x2 = ox + nx(), y2 = oy + nx();
        x = ox + nx();
        y = oy + nx();
        p.cubicTo(rx1, ry1, x2, y2, x, y);
        lcx = x2;
        lcy = y2;
      case 'Q':
        final x1 = ox + nx(), y1 = oy + nx();
        x = ox + nx();
        y = oy + nx();
        p.quadraticBezierTo(x1, y1, x, y);
        lcx = x1;
        lcy = y1;
      case 'T':
        final qx =
            (prev == 'Q' || prev == 'T') && lcx != null ? 2 * x - lcx : x;
        final qy =
            (prev == 'Q' || prev == 'T') && lcy != null ? 2 * y - lcy : y;
        x = ox + nx();
        y = oy + nx();
        p.quadraticBezierTo(qx, qy, x, y);
        lcx = qx;
        lcy = qy;
      case 'A':
        final rx = nx(), ry = nx(), rot = nx();
        final large = flag(), sweep = flag();
        x = ox + nx();
        y = oy + nx();
        p.arcToPoint(Offset(x, y),
            radius: Radius.elliptical(rx, ry),
            rotation: rot,
            largeArc: large,
            clockwise: sweep);
        lcx = null;
      case 'Z':
        p.close();
        x = sx;
        y = sy;
        lcx = null;
      default:
        throw FormatException('svg path: $cmd');
    }
    prev = cmd.toUpperCase();
  }
  return p;
}
