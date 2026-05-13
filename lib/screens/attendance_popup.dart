import 'package:absensi_mobile/services/attendance_location_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

class AttendancePopup {
  static void show(
    BuildContext context, {
    required String text,
    required Color color,
    required IconData icon,
    required Map<String, String>? location,
  }) {
    final lat = double.tryParse(location?["lat"] ?? "");
    final lng = double.tryParse(location?["lng"] ?? "");
    final hasLocation = lat != null && lng != null;
    final mapCenter = hasLocation
        ? LatLng(lat, lng)
        : const LatLng(-2.5489, 118.0149);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AttendanceDialog(
        text: text,
        color: color,
        icon: icon,
        location: location,
        hasLocation: hasLocation,
        mapCenter: mapCenter,
      ),
    );
  }
}

class _AttendanceDialog extends StatefulWidget {
  const _AttendanceDialog({
    required this.text,
    required this.color,
    required this.icon,
    required this.location,
    required this.hasLocation,
    required this.mapCenter,
  });

  final String text;
  final Color color;
  final IconData icon;
  final Map<String, String>? location;
  final bool hasLocation;
  final LatLng mapCenter;

  @override
  State<_AttendanceDialog> createState() => _AttendanceDialogState();
}

class _AttendanceDialogState extends State<_AttendanceDialog> {
  late String addressText;

  @override
  void initState() {
    super.initState();
    addressText =
        widget.location?["address"] ?? "Location is not available right now";
    _loadStreetName();
  }

  Future<void> _loadStreetName() async {
    if (!widget.hasLocation || !_isLoadingAddress(addressText)) return;

    final address = await AttendanceLocationService.resolveAddress(
      latitude: widget.mapCenter.latitude,
      longitude: widget.mapCenter.longitude,
    );

    if (!mounted) return;
    setState(() {
      addressText = address == null || address.isEmpty
          ? "Street name is not available"
          : address;
    });
  }

  bool _isLoadingAddress(String value) {
    return value == "Loading street name..." ||
        value.startsWith('Lat ') ||
        value.trim().isEmpty;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            /// HEADER
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: widget.color,
                  child: Icon(widget.icon, color: Colors.white),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.text,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 15),

            ///MAP
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                height: 150,
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: widget.mapCenter,
                    initialZoom: widget.hasLocation ? 16 : 4,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          "https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png",
                      subdomains: ['a', 'b', 'c'],
                      userAgentPackageName: 'com.absensi.app',
                    ),
                    if (widget.hasLocation)
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: widget.mapCenter,
                            width: 40,
                            height: 40,
                            child: const Icon(
                              Icons.location_on,
                              color: Colors.red,
                              size: 40,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 15),

            ///LOCATION TEXT
            Row(
              children: [
                const Icon(Icons.location_on, color: Colors.red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    addressText,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 20),

            /// BUTTON
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0E0561),
                ),
                child: const Text("OK", style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
