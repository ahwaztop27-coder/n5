import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import '../core/api.dart';

class PickedLocation {
  final double lat;
  final double lng;
  final String address;
  const PickedLocation({required this.lat, required this.lng, required this.address});
}

class LocationPickerScreen extends StatefulWidget {
  final double? initialLat;
  final double? initialLng;
  const LocationPickerScreen({super.key, this.initialLat, this.initialLng});

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  static const LatLng _defaultPoint = LatLng(31.2800, 49.6035);
  final MapController _mapController = MapController();
  final TextEditingController _search = TextEditingController();
  LatLng? _point;
  bool _hasSelection = false;
  String _address = '';
  bool _locating = false;
  bool _searching = false;
  bool _resolving = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialLat != null && widget.initialLng != null) {
      _point = LatLng(widget.initialLat!, widget.initialLng!);
      _hasSelection = true;
      _resolveAddress(_point!);
    } else {
      _point = _defaultPoint;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _currentLocation() async {
    setState(() { _locating = true; _error = null; });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('موقعیت مکانی گوشی خاموش است. ابتدا GPS را روشن کنید.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw Exception('دسترسی مکان‌یابی به برنامه داده نشده است.');
      }
      final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      final next = LatLng(p.latitude, p.longitude);
      setState(() { _point = next; _hasSelection = true; _results = []; });
      _mapController.move(next, 17);
      await _resolveAddress(next);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _resolveAddress(LatLng p) async {
    setState(() { _resolving = true; _error = null; });
    try {
      final result = await Api.instance.reverseLocation(p.latitude, p.longitude);
      if (mounted) setState(() => _address = result);
    } catch (_) {
      try {
        final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
          'format': 'jsonv2', 'lat': '${p.latitude}', 'lon': '${p.longitude}', 'accept-language': 'fa',
        });
        final response = await http.get(uri, headers: {'User-Agent': 'NobatHajipour/1.0 (Android app)'}).timeout(const Duration(seconds: 15));
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (response.statusCode == 200 && data is Map && mounted) {
          setState(() => _address = (data['display_name'] ?? '').toString());
        }
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  Future<void> _searchPlace() async {
    final q = _search.text.trim();
    if (q.isEmpty) return;
    setState(() { _searching = true; _error = null; _results = []; });
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
        'q': q, 'format': 'jsonv2', 'limit': '5', 'accept-language': 'fa',
      });
      final response = await http.get(uri, headers: {'User-Agent': 'NobatHajipour/1.0 (Android app)'}).timeout(const Duration(seconds: 15));
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (response.statusCode != 200 || data is! List) throw Exception('جستجوی مکان انجام نشد.');
      setState(() => _results = data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
      if (_results.isEmpty) setState(() => _error = 'مکانی با این مشخصات پیدا نشد.');
    } catch (e) {
      if (mounted) setState(() => _error = 'جستجوی مکان انجام نشد. لطفاً اتصال اینترنت خود را بررسی کنید و دوباره تلاش کنید.');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _chooseResult(Map<String, dynamic> item) async {
    final lat = double.tryParse('${item['lat']}');
    final lng = double.tryParse('${item['lon']}');
    if (lat == null || lng == null) return;
    final p = LatLng(lat, lng);
    setState(() { _point = p; _hasSelection = true; _address = (item['display_name'] ?? '').toString(); _results = []; });
    _mapController.move(p, 17);
  }

  void _confirm() {
    final p = _point;
    if (p == null || !_hasSelection) return;
    Navigator.pop(context, PickedLocation(lat: p.latitude, lng: p.longitude, address: _address));
  }

  @override
  Widget build(BuildContext context) {
    final center = _point ?? _defaultPoint;
    return Scaffold(
      appBar: AppBar(
        title: const Text('انتخاب موقعیت روی نقشه', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
        leading: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.arrow_back_rounded)),
      ),
      body: Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 10), child: Column(children: [
          Row(children: [
            Expanded(child: TextField(controller: _search, textInputAction: TextInputAction.search, onSubmitted: (_) => _searchPlace(), decoration: const InputDecoration(hintText: 'جستجوی آدرس، خیابان یا محله', prefixIcon: Icon(Icons.search_rounded)))),
            const SizedBox(width: 8),
            SizedBox(height: 52, child: FilledButton(onPressed: _searching ? null : _searchPlace, child: _searching ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('جستجو'))),
          ]),
          if (_results.isNotEmpty) Container(margin: const EdgeInsets.only(top: 8), constraints: const BoxConstraints(maxHeight: 160), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE5EAEF))), child: ListView.separated(shrinkWrap: true, itemCount: _results.length, separatorBuilder: (_, __) => const Divider(height: 1), itemBuilder: (_, i) => ListTile(dense: true, leading: const Icon(Icons.place_outlined, color: Color(0xFF167D72)), title: Text('${_results[i]['display_name'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)), onTap: () => _chooseResult(_results[i])))),
        ])),
        Expanded(child: Stack(children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(initialCenter: center, initialZoom: 14, onTap: (_, p) { setState(() { _point = p; _hasSelection = true; _results = []; }); _resolveAddress(p); }),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'ir.hajipour.nobat_native', maxZoom: 19),
              if (_point != null && _hasSelection) MarkerLayer(markers: [Marker(point: _point!, width: 54, height: 60, child: const Icon(Icons.location_pin, size: 52, color: Color(0xFFE05252)))]),
              RichAttributionWidget(attributions: [TextSourceAttribution('© OpenStreetMap contributors')]),
            ],
          ),
          Positioned(left: 14, bottom: 14, child: FloatingActionButton.small(heroTag: 'my_location', backgroundColor: Colors.white, foregroundColor: const Color(0xFF176B63), onPressed: _locating ? null : _currentLocation, child: _locating ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location_rounded))),
          Positioned(top: 12, right: 12, child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), decoration: BoxDecoration(color: Colors.white.withValues(alpha: .95), borderRadius: BorderRadius.circular(12)), child: const Text('برای انتخاب محل، روی نقشه ضربه بزنید', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)))),
        ])),
        Container(width: double.infinity, padding: const EdgeInsets.fromLTRB(16, 12, 16, 18), decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(22)), boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, -4))]), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [const Icon(Icons.place_rounded, color: Color(0xFF176B63)), const SizedBox(width: 7), const Text('موقعیت انتخاب‌شده', style: TextStyle(fontWeight: FontWeight.w800)), const Spacer(), if (_resolving) const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))]),
          const SizedBox(height: 6),
          Text(_address.isEmpty ? 'نشانی پس از انتخاب موقعیت نمایش داده می‌شود.' : _address, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF5F6B76), fontSize: 12)),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 11))),
          const SizedBox(height: 12),
          SizedBox(height: 52, child: FilledButton.icon(onPressed: _point == null || !_hasSelection ? null : _confirm, icon: const Icon(Icons.check_circle_outline_rounded), label: const Text('تأیید و ارسال موقعیت', style: TextStyle(fontWeight: FontWeight.bold)))),
        ])),
      ]),
    );
  }
}
