import 'package:flutter/material.dart';

const ink = Color(0xffeaecef),
    muted = Color(0xffa8b0bb),
    accent = Color(0xfffcd535),
    onAccent = Color(0xff181a20),
    accentSurface = Color(0xff373016),
    line = Color(0xff3c434a),
    surface = Color(0xff1e2329),
    raisedSurface = Color(0xff2b3139),
    bg = Color(0xff181a20),
    successInk = Color(0xff2ebd85),
    errorInk = Color(0xfff87187),
    errorSurface = Color(0xff3d242e);
Text t(
  String s, {
  double size = 14,
  Color color = ink,
  FontWeight weight = FontWeight.w400,
  double? spacing,
  double height = 1.3,
}) => Text(
  s,
  style: TextStyle(
    fontSize: size,
    color: color,
    fontWeight: weight,
    letterSpacing: spacing,
    height: height,
  ),
);
Widget gap(double h) => SizedBox(height: h);
Widget hgap(double w) => SizedBox(width: w);
Widget box(Widget child, {double? pad}) => Builder(
  builder: (context) => Container(
    width: double.infinity,
    // Phones get a narrower margin, leaving more room for the text.
    padding: EdgeInsets.all(
      pad ?? (MediaQuery.sizeOf(context).width < 600 ? 18 : 24),
    ),
    decoration: BoxDecoration(
      color: surface,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  ),
);
Widget tileIcon(
  IconData icon, {
  Color color = accent,
  Color fill = accentSurface,
  double size = 36,
}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(
    color: fill,
    borderRadius: BorderRadius.circular(10),
  ),
  child: Icon(icon, size: size * .51, color: color),
);

/// The app mark: Option 11 "Festive pattern" from store-assets/avm-bazaar-artwork-options.pdf,
/// drawn on the same 512-unit grid as store-assets/icon-512.png.
class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 35});
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * .28),
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _Mark()),
    ),
  );
}

class _Mark extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 512, s.height / 512);
    c.drawRect(const Rect.fromLTWH(0, 0, 512, 512), Paint()..color = accent);
    // Diamond-and-dot pattern on a 64-unit tile.
    final faint = onAccent.withValues(alpha: .14);
    final line = Paint()
      ..color = faint
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    final dot = Paint()..color = faint;
    for (var x = 0.0; x < 512; x += 64) {
      for (var y = 0.0; y < 512; y += 64) {
        c.drawPath(
          Path()
            ..moveTo(x + 32, y + 4)
            ..lineTo(x + 60, y + 32)
            ..lineTo(x + 32, y + 60)
            ..lineTo(x + 4, y + 32)
            ..close(),
          line,
        );
        c.drawCircle(Offset(x + 32, y + 32), 5, dot);
      }
    }
    // Medallion and its ring.
    const centre = Offset(256, 256);
    c.drawCircle(centre, 170, Paint()..color = onAccent);
    c.drawCircle(
      centre,
      186,
      Paint()
        ..color = onAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    // The AVM mark (40-unit grid) in yellow.
    c.translate(140, 136);
    c.scale(5.8);
    final p = Paint()..color = accent;
    c.drawPath(
      Path()
        ..moveTo(7, 29)
        ..lineTo(17.7, 10)
        ..lineTo(23, 10)
        ..lineTo(12.3, 29)
        ..close(),
      p,
    );
    c.drawPath(
      Path()
        ..moveTo(20, 21)
        ..lineTo(23.2, 15.4)
        ..lineTo(32, 29)
        ..lineTo(25.5, 29)
        ..close(),
      p,
    );
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

/// The AVM bazaar name beside the mark, left out where it would be too small to read.
class BrandName extends StatelessWidget {
  const BrandName({super.key});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < 72
        ? const SizedBox.shrink()
        : FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                t('AVM ', size: 22, spacing: -.6, weight: FontWeight.w900),
                t(
                  'bazaar',
                  size: 22,
                  spacing: -.6,
                  weight: FontWeight.w700,
                  color: accent,
                ),
              ],
            ),
          ),
  );
}

class Entries extends StatelessWidget {
  const Entries(this.entries, {super.key});
  final Map<String, String> entries;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final entry in entries.entries)
        if (entry.value.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: SelectableText.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${entry.key}\n',
                    style: const TextStyle(color: muted, fontSize: 12),
                  ),
                  TextSpan(text: entry.value),
                ],
              ),
            ),
          ),
    ],
  );
}
