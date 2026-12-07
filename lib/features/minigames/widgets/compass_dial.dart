import 'dart:math';

import 'package:flutter/material.dart';
import 'package:samay/core/design_tokens/app_colors.dart';
import 'package:samay/core/design_tokens/app_spacing.dart';
import 'package:samay/core/theme/app_palette_context.dart';

/// One seat shown on the compass dial.
@immutable
class CompassSeat {
  const CompassSeat({required this.id, required this.name});

  final String id;
  final String name;
}

/// A round compass dial: the room is laid around the rim and a single needle
/// pivots from the hub. The caller owns the needle angle (it animates there);
/// this widget only paints, so the same dial renders identically on every
/// device from the same server-provided [angle].
///
/// Angles are degrees clockwise from 12 o'clock, matching the server's
/// `compass_angle` so the wedge that contains the needle is the announced seat.
class CompassDial extends StatelessWidget {
  const CompassDial({
    super.key,
    required this.seats,
    required this.angle,
    this.highlightId,
    this.size = 300,
  });

  /// The seats around the rim, in dial order. Seat `k` owns the wedge that
  /// starts at `k * 360 / n` degrees.
  final List<CompassSeat> seats;

  /// Needle bearing in degrees (clockwise from 12 o'clock).
  final double angle;

  /// The seat the needle is resting on, drawn with emphasis (null while the
  /// dial spins or before the first settle).
  final String? highlightId;

  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CompassPainter(
          seats: seats,
          angle: angle,
          highlightId: highlightId,
          face: palette.surfaceAlt,
          rim: palette.border,
          hairline: palette.hairline,
          needle: palette.foreground,
          accent: AppColors.discoGold,
          label: palette.mutedForeground,
          highlighted: palette.foreground,
        ),
        child: _SeatLabels(seats: seats, size: size, angle: angle),
      ),
    );
  }
}

/// The seat names, placed just inside the rim at each seat's wedge center.
///
/// Laid out as real widgets (not painted text) so they inherit the ambient
/// text scale and stay legible; each is rotated to sit upright regardless of
/// where its wedge falls.
class _SeatLabels extends StatelessWidget {
  const _SeatLabels({
    required this.seats,
    required this.size,
    required this.angle,
  });

  final List<CompassSeat> seats;
  final double size;
  final double angle;

  @override
  Widget build(BuildContext context) {
    if (seats.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    final radius = size / 2 - 34;
    final centre = size / 2;
    final step = 360 / seats.length;
    return Stack(
      children: [
        for (var i = 0; i < seats.length; i++)
          Builder(
            builder: (_) {
              final bearing = i * step + step / 2;
              final rad = (bearing - 90) * pi / 180;
              final dx = centre + radius * cos(rad);
              final dy = centre + radius * sin(rad);
              final resting = (seats[i].id == _nearestSeatId()).toString();
              return Positioned(
                left: dx - 44,
                top: dy - 12,
                width: 88,
                child: Text(
                  seats[i].name,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: resting == 'true'
                        ? palette.foreground
                        : palette.mutedForeground,
                    fontWeight: resting == 'true'
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  /// The seat whose wedge contains the current needle bearing.
  String? _nearestSeatId() {
    if (seats.isEmpty) return null;
    final step = 360 / seats.length;
    final normalised = ((angle % 360) + 360) % 360;
    final index = ((normalised - step / 2 + 360) % 360) ~/ step;
    return seats[index % seats.length].id;
  }
}

class _CompassPainter extends CustomPainter {
  _CompassPainter({
    required this.seats,
    required this.angle,
    required this.highlightId,
    required this.face,
    required this.rim,
    required this.hairline,
    required this.needle,
    required this.accent,
    required this.label,
    required this.highlighted,
  });

  final List<CompassSeat> seats;
  final double angle;
  final String? highlightId;
  final Color face;
  final Color rim;
  final Color hairline;
  final Color needle;
  final Color accent;
  final Color label;
  final Color highlighted;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final outer = size.width / 2;
    final faceRect = Rect.fromCircle(center: centre, radius: outer);

    canvas.drawCircle(centre, outer, Paint()..color = face);
    canvas.drawCircle(
      centre,
      outer,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = rim,
    );

    final n = seats.length;
    if (n > 0) {
      final step = 2 * pi / n;
      // A hairline between wedges, and an accent wash over the resting seat.
      final divider = Paint()
        ..strokeWidth = 1
        ..color = hairline;
      for (var i = 0; i < n; i++) {
        final start = i * step - pi / 2 - step / 2;
        canvas.drawLine(
          centre,
          centre + Offset(cos(start), sin(start)) * (outer - 20),
          divider,
        );
        if (seats[i].id == highlightId) {
          final wedge = Path()
            ..moveTo(centre.dx, centre.dy)
            ..arcTo(faceRect.deflate(4), start, step, false)
            ..close();
          canvas.drawPath(wedge, Paint()..color = accent.withValues(alpha: 0.14));
        }
      }
    }

    // The needle: a thin spindle from the hub toward the rim.
    final rad = (angle - 90) * pi / 180;
    final tip = centre + Offset(cos(rad), sin(rad)) * (outer - 26);
    final tail = centre - Offset(cos(rad), sin(rad)) * 18;
    final shaft = Paint()
      ..color = needle
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(tail, tip, shaft);
    // Hub cap.
    canvas.drawCircle(centre, 12, Paint()..color = needle);
    canvas.drawCircle(centre, 6, Paint()..color = face);
    // Cardinal ticks at N/E/S/W for orientation.
    final tick = Paint()
      ..color = label
      ..strokeWidth = 2;
    for (var q = 0; q < 4; q++) {
      final a = q * pi / 2 - pi / 2;
      final inner = centre + Offset(cos(a), sin(a)) * (outer - 12);
      final end = centre + Offset(cos(a), sin(a)) * (outer - 2);
      canvas.drawLine(inner, end, tick);
    }
  }

  @override
  bool shouldRepaint(_CompassPainter old) =>
      old.angle != angle ||
      old.highlightId != highlightId ||
      old.seats != seats ||
      old.face != face;
}

/// A small legend chip for the dial's prompt tier.
class CompassTierChip extends StatelessWidget {
  const CompassTierChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.hairline),
      ),
      child: Text(
        label.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: palette.mutedForeground,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}
