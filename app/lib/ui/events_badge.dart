import 'package:flutter/material.dart';

import '../core/api.dart';
import 'growth_screens.dart';

/// أيقونة عائمة في الغرفة تظهر فقط عند وجود فعالية جارية، وتفتح شاشة الفعاليات.
class EventsFloatingIcon extends StatefulWidget {
  const EventsFloatingIcon({super.key});
  @override
  State<EventsFloatingIcon> createState() => _EventsFloatingIconState();
}

class _EventsFloatingIconState extends State<EventsFloatingIcon> {
  bool live = false;

  @override
  void initState() {
    super.initState();
    Api.i.get('/events').then((r) {
      final l = ((r as Map)['events'] as List).cast<Map>();
      if (mounted) setState(() => live = l.any((e) => e['live'] == true));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (!live) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const EventsScreen())),
        child: Container(
          width: 46, height: 46,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFFF7AB6), Color(0xFFFFB35C)])),
          child: const Icon(Icons.celebration_rounded, color: Colors.white, size: 26),
        ),
      ),
    );
  }
}
