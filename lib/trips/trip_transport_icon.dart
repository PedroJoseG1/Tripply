import 'package:flutter/material.dart';

import 'trip.dart';

extension TripTransportIcon on TripTransport {
  IconData get icon => switch (this) {
    TripTransport.car => Icons.directions_car_filled_rounded,
    TripTransport.bus => Icons.directions_bus_rounded,
    TripTransport.train => Icons.train_rounded,
    TripTransport.plane => Icons.flight_rounded,
    TripTransport.boat => Icons.directions_boat_filled_rounded,
  };
}
