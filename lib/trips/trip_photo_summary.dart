import 'package:flutter/material.dart';

import 'photo_thumbnail.dart';
import '../l10n/tripply_strings.dart';

class TripPhotoSummary extends StatelessWidget {
  const TripPhotoSummary({super.key, required this.photoIds});

  final Iterable<String> photoIds;

  @override
  Widget build(BuildContext context) {
    final ids = photoIds.toSet().toList();
    if (ids.isEmpty) return const SizedBox.shrink();
    final count = ids.length.clamp(1, 4);
    final previews = List.generate(
      count,
      (index) =>
          ids[count == 1
              ? 0
              : (index * (ids.length - 1) / (count - 1)).round()],
    );

    return Semantics(
      label: tr('Vista previa de {0} fotos del viaje', [ids.length]),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 104,
          child: Row(
            children: [
              for (var index = 0; index < previews.length; index++) ...[
                if (index > 0) const SizedBox(width: 4),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PhotoThumbnail(
                        key: ValueKey(previews[index]),
                        id: previews[index],
                      ),
                      if (index == previews.length - 1 && ids.length > count)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x66241711), Color(0xCC241711)],
                            ),
                          ),
                          child: SizedBox.expand(),
                        ),
                      if (index == previews.length - 1 && ids.length > count)
                        Center(
                          child: Text(
                            '+${ids.length - count}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
