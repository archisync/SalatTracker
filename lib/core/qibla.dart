import 'dart:math' as math;

import 'astronomy.dart';

class Qibla {
  static const kaabaLat = 21.422487;
  static const kaabaLng = 39.826206;

  /// Initial great-circle bearing from the given point to the Kaaba, in degrees
  /// clockwise from true north.
  static double bearing(double lat, double lng) {
    final dLng = dtr(kaabaLng - lng);
    final y = math.sin(dLng);
    final x = math.cos(dtr(lat)) * math.tan(dtr(kaabaLat)) - math.sin(dtr(lat)) * math.cos(dLng);
    return fixAngle(rtd(math.atan2(y, x)));
  }

  /// Great-circle distance to the Kaaba in kilometres.
  static double distanceKm(double lat, double lng) {
    const r = 6371.0;
    final dLat = dtr(kaabaLat - lat);
    final dLng = dtr(kaabaLng - lng);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(dtr(lat)) * math.cos(dtr(kaabaLat)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * r * math.asin(math.sqrt(a));
  }

  static String compassPoint(double deg) {
    const pts = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW'];
    return pts[((deg % 360) / 22.5 + 0.5).floor() % 16];
  }
}
