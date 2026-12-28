import 'package:flutter/material.dart';

import '../l10n/tripply_strings.dart';
import '../wrapped/animation/journey_renderer.dart';
import '../wrapped/animation/journey_timeline.dart';
import '../wrapped/animation/world_map.dart';
import '../wrapped/travel_wrapped.dart';
import '../wrapped/video/wrapped_video_options.dart';
import 'wrapped_example.dart';

/// The tutorial plays just the flight scene using the same painter as the MP4.
class WrappedStoryPreview extends StatefulWidget {
  const WrappedStoryPreview({super.key, required this.progress, this.onTap});

  final Animation<double> progress;
  final VoidCallback? onTap;

  @override
  State<WrappedStoryPreview> createState() => _WrappedStoryPreviewState();
}

class _WrappedStoryPreviewState extends State<WrappedStoryPreview> {
  JourneyRenderer? _renderer;
  late JourneyMoment _flight;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    JourneyRenderer? renderer;
    try {
      final map = await WorldMap.load();
      if (!mounted) return;
      final year = DateTime.now().year;
      final wrapped = TravelWrapped.create(
        year: year,
        confirmedTrips: [exampleFlight(year)],
      );
      final timeline = JourneyTimeline(wrapped: wrapped, map: map);
      final index = timeline.moments.indexWhere(
        (moment) => moment.kind == JourneyMomentKind.route,
      );
      _flight = timeline.moments[index];
      renderer = JourneyRenderer(
        timeline: timeline,
        map: map,
        options: const WrappedVideoOptions(formatId: 'square'),
      );
      await renderer.prepareMoment(index);
      if (!mounted) {
        renderer.dispose();
        return;
      }
      setState(() => _renderer = renderer);
    } catch (_) {
      // The privacy story remains readable if the map asset is unavailable.
      renderer?.dispose();
    }
  }

  @override
  void dispose() {
    _renderer?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: widget.onTap != null,
      label: tr('Ver un Wrapped de ejemplo'),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(child: _buildAnimation()),
            if (widget.onTap != null)
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: widget.onTap,
                  child: const Align(
                    alignment: Alignment.bottomRight,
                    child: Padding(
                      padding: EdgeInsets.all(12),
                      child: CircleAvatar(
                        backgroundColor: Colors.white,
                        foregroundColor: Color(0xFF402112),
                        child: Icon(Icons.play_arrow_rounded, size: 28),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAnimation() {
    final renderer = _renderer;
    if (renderer == null) {
      return const Center(
        child: Icon(
          Icons.flight_takeoff_rounded,
          color: Colors.white,
          size: 52,
        ),
      );
    }
    final total = renderer.timeline.duration.inMicroseconds;
    // Skip the transition from the preceding scene and hold the arrival briefly.
    final start = _flight.start + JourneyRenderer.sceneTransitionDuration;
    final span = _flight.end - start;
    return AnimatedBuilder(
      animation: widget.progress,
      builder: (context, _) {
        final cycle = (widget.progress.value * 3) % 1;
        final elapsed = start + span * (cycle / .85).clamp(0.0, .999);
        return CustomPaint(
          painter: JourneyPainter(renderer, elapsed.inMicroseconds / total),
          size: Size.infinite,
        );
      },
    );
  }
}
