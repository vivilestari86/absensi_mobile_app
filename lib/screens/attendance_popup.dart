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
    final MapController mapController = MapController();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) {
        //AUTO ZOOM ANIMATION
        if (location != null &&
            location["lat"] != null &&
            location["lng"] != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            final lat = double.tryParse(location["lat"]!) ?? 0;
            final lng = double.tryParse(location["lng"]!) ?? 0;

            for (double zoom = 5; zoom <= 16; zoom += 1) {
              await Future.delayed(const Duration(milliseconds: 50));
              mapController.move(LatLng(lat, lng), zoom);
            }
          });
        }

        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                /// HEADER
                Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: color,
                      child: Icon(icon, color: Colors.white),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        text,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 15),

                ///MAP
                (location == null ||
                        location["lat"] == null ||
                        location["lng"] == null)
                    ? Container(
                        height: 120,
                        alignment: Alignment.center,
                        child: const CircularProgressIndicator(),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: SizedBox(
                          height: 150,
                          child: FlutterMap(
                            mapController: mapController,
                            options: MapOptions(
                              initialCenter: LatLng(
                                double.tryParse(location["lat"]!) ?? 0,
                                double.tryParse(location["lng"]!) ?? 0,
                              ),
                              initialZoom: 5,
                            ),
                            children: [
                              TileLayer(
                                urlTemplate:
                                    "https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}{r}.png",
                                subdomains: ['a', 'b', 'c'],
                                userAgentPackageName: 'com.absensi.app',
                              ),
                              MarkerLayer(
                                markers: [
                                  Marker(
                                    point: LatLng(
                                      double.tryParse(location["lat"]!) ?? 0,
                                      double.tryParse(location["lng"]!) ?? 0,
                                    ),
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
                        location?["address"] ?? "Loading location...",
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
                    child: const Text(
                      "OK",
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}