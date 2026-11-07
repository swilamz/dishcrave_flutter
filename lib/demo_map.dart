import 'package:flutter/material.dart';

import 'data.dart';
import 'widgets.dart';
import 'discovery.dart';

class NearbyDemoMap extends StatefulWidget {
  const NearbyDemoMap({super.key, required this.places});
  final List<Restaurant> places;
  @override
  State<NearbyDemoMap> createState() => _NearbyDemoMapState();
}

class _NearbyDemoMapState extends State<NearbyDemoMap> {
  int? selected;
  @override
  Widget build(BuildContext context) {
    final place =
        widget.places.where((r) => r.id == selected).firstOrNull ??
        widget.places.firstOrNull;
    if (place == null) {
      return const EmptyState(
        'No nearby matches',
        'Clear the search or choose another category.',
      );
    }
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Nearby tables', style: heading),
          const SizedBox(height: 6),
          const Text(
            'Demo neighborhood · Illustrative locations',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: 340,
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _NeighborhoodPainter()),
                    ),
                    const Align(
                      alignment: Alignment.center,
                      child: CircleAvatar(
                        radius: 13,
                        backgroundColor: cream,
                        child: Icon(Icons.my_location, color: teal, size: 21),
                      ),
                    ),
                    ...widget.places.map((r) {
                      const points = [
                        Offset(.3, .18),
                        Offset(.72, .28),
                        Offset(.65, .68),
                        Offset(.18, .62),
                        Offset(.4, .85),
                      ];
                      final pos = points[r.id];
                      return Positioned(
                        left: pos.dx * (box.maxWidth - 65),
                        top: pos.dy * 280,
                        child: Semantics(
                          key: ValueKey('map-place-${r.id}'),
                          label: r.name,
                          button: true,
                          child: GestureDetector(
                            onTap: () => setState(() => selected = r.id),
                            child: Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: place.id == r.id ? teal : cream,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: teal),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.restaurant,
                                    size: 16,
                                    color: place.id == r.id ? cream : teal,
                                  ),
                                  Text(
                                    ' ${r.rating}',
                                    style: TextStyle(
                                      color: place.id == r.id ? cream : teal,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              place.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(place.cuisine),
            trailing: const Icon(Icons.chevron_right, color: teal),
            onTap: () => openRestaurant(context, place),
          ),
        ],
      ),
    );
  }
}

class _NeighborhoodPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(soft, BlendMode.src);
    final park = Paint()..color = olive.withValues(alpha: .2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * .55, 40, 100, 90),
        const Radius.circular(12),
      ),
      park,
    );
    final river = Paint()
      ..color = teal.withValues(alpha: .17)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 38;
    canvas.drawPath(
      Path()
        ..moveTo(size.width * .9, 0)
        ..cubicTo(
          size.width * .4,
          130,
          size.width,
          220,
          size.width * .7,
          size.height,
        ),
      river,
    );
    final roads = Paint()
      ..color = cream
      ..strokeWidth = 9;
    for (var i = -4; i < 10; i++) {
      canvas.drawLine(
        Offset(i * 62, 0),
        Offset(i * 62 + 170, size.height),
        roads,
      );
      canvas.drawLine(
        Offset(0, i * 64),
        Offset(size.width, i * 64 - 90),
        roads,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
