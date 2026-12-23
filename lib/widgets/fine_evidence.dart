import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../screens/tracking_screen.dart' show osmTiles;
import '../services/attendance_service.dart';
import '../theme.dart';
import 'app_window.dart';
import 'map_pin.dart';

/// 📷📍 بەڵگەی لێبڕین: وێنە و شوێن (ئەگەر هەبن).
/// [loadPhoto] بۆ تاقیکردنەوە؛ بە بنەڕەت لە Supabase.
class FineEvidence extends StatelessWidget {
  const FineEvidence({super.key, this.photo, this.lat, this.lng, this.loadPhoto});

  final String? photo;
  final double? lat, lng;
  final Future<Uint8List> Function(String path)? loadPhoto;

  bool get _hasPlace => lat != null && lng != null;

  Future<void> _openMap() =>
      launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng'), mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    if (photo == null && !_hasPlace) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: SizedBox(
        height: 116,
        child: Row(children: [
          if (photo != null)
            Expanded(child: _FinePhoto(path: photo!, load: loadPhoto ?? AttendanceService.finePhoto)),
          if (photo != null && _hasPlace) const SizedBox(width: 8),
          if (_hasPlace)
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: Stack(children: [
                  // نەخشەی بچووک: تەنها پیشاندان، دەستلێدان ← Google Maps
                  IgnorePointer(
                    child: FlutterMap(
                      options: MapOptions(initialCenter: LatLng(lat!, lng!), initialZoom: 16),
                      children: [
                        osmTiles(),
                        MarkerLayer(markers: [pinMarker(LatLng(lat!, lng!), size: 34, color: AppColors.danger)]),
                      ],
                    ),
                  ),
                  Positioned.fill(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(key: const ValueKey('fine-map'), onTap: _openMap),
                    ),
                  ),
                  PositionedDirectional(
                    bottom: 6,
                    start: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: const Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.place_rounded, size: 14, color: Colors.white),
                        SizedBox(width: 3),
                        Text('شوێن', style: TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _FinePhoto extends StatefulWidget {
  const _FinePhoto({required this.path, required this.load});

  final String path;
  final Future<Uint8List> Function(String path) load;

  @override
  State<_FinePhoto> createState() => _FinePhotoState();
}

class _FinePhotoState extends State<_FinePhoto> {
  late final Future<Uint8List> _bytes = widget.load(widget.path);

  void _full(Uint8List b) => showPhotoViewer(context, MemoryImage(b), title: 'وێنەی بەڵگە');

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: FutureBuilder<Uint8List>(
          future: _bytes,
          builder: (context, s) {
            final b = s.data;
            if (b == null) {
              return Container(
                color: AppColors.mint,
                alignment: Alignment.center,
                child: s.hasError
                    ? Text('وێنەکە بار نەبوو', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted))
                    : const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
              );
            }
            return Stack(fit: StackFit.expand, children: [
              Image.memory(b, fit: BoxFit.cover),
              Material(
                color: Colors.transparent,
                child: InkWell(key: const ValueKey('fine-photo'), onTap: () => _full(b)),
              ),
              PositionedDirectional(
                bottom: 6,
                start: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.photo_camera_rounded, size: 14, color: Colors.white),
                    SizedBox(width: 3),
                    Text('وێنە', style: TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
            ]);
          },
        ),
      );
}
