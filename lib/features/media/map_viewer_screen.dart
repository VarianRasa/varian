import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:forui/forui.dart';
import 'package:latlong2/latlong.dart';
import 'package:varian/app/theme.dart';
import 'package:varian/app/widgets/forui_primitives.dart';
import 'package:varian/domain/models/node_payload.dart';
import 'package:varian/features/media/map_location_service.dart';

class MapViewerScreen extends StatefulWidget {
  final MapPayload initialPayload;
  final void Function(MapPayload updatedPayload) onSaveAndExit;
  final MapLocationService? locationService;

  const MapViewerScreen({
    super.key,
    required this.initialPayload,
    required this.onSaveAndExit,
    this.locationService,
  });

  @override
  State<MapViewerScreen> createState() => _MapViewerScreenState();
}

class _MapViewerScreenState extends State<MapViewerScreen> {
  late MapPayload _payload;
  late LatLng _center;
  late final TextEditingController _titleController;
  late final TextEditingController _addressController;
  late final TextEditingController _searchController;
  late final MapLocationService _locationService;
  List<MapLocationResult> _results = const [];
  bool _isSearching = false;
  String? _error;
  Timer? _reverseTimer;

  @override
  void initState() {
    super.initState();
    _payload = widget.initialPayload;
    _center = LatLng(_payload.latitude, _payload.longitude);
    _titleController = TextEditingController(text: _payload.locationTitle);
    _addressController = TextEditingController(text: _payload.address);
    _searchController = TextEditingController();
    _locationService = widget.locationService ?? MapLocationService();
  }

  @override
  void dispose() {
    _reverseTimer?.cancel();
    _titleController.dispose();
    _addressController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _updatePoint(LatLng point, {bool reverse = true}) {
    setState(() {
      _center = point;
      _payload = MapPayload(
        locationTitle: _payload.locationTitle,
        address: _payload.address,
        latitude: point.latitude,
        longitude: point.longitude,
        zoomLevel: _payload.zoomLevel,
      );
    });
    if (!reverse) return;
    _reverseTimer?.cancel();
    _reverseTimer = Timer(const Duration(milliseconds: 700), _reverseGeocode);
  }

  Future<void> _reverseGeocode() async {
    try {
      final result = await _locationService.reverse(
        _payload.latitude,
        _payload.longitude,
      );
      if (!mounted || result == null) return;
      setState(() {
        _addressController.text = result.displayName;
        _payload = MapPayload(
          locationTitle: _payload.locationTitle,
          address: result.displayName,
          latitude: _payload.latitude,
          longitude: _payload.longitude,
          zoomLevel: _payload.zoomLevel,
        );
        _error = null;
      });
    } on MapLocationServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _search() async {
    setState(() {
      _isSearching = true;
      _error = null;
    });
    try {
      final results = await _locationService.search(_searchController.text);
      if (mounted) setState(() => _results = results);
    } on MapLocationServiceException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _selectResult(MapLocationResult result) {
    _addressController.text = result.displayName;
    _updatePoint(LatLng(result.latitude, result.longitude), reverse: false);
    setState(() {
      _payload = MapPayload(
        locationTitle: _payload.locationTitle,
        address: result.displayName,
        latitude: result.latitude,
        longitude: result.longitude,
        zoomLevel: _payload.zoomLevel,
      );
      _results = const [];
    });
  }

  void _saveAndExit() {
    widget.onSaveAndExit(_payload);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.theme.appTokens;
    return UiPageScaffold(
      title: const Text(
        'MAP LOCATION',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
      leading: UiIconButton(
        icon: Icons.arrow_back,
        onPressed: () => Navigator.of(context).maybePop(),
        tooltip: 'Back',
      ),
      actions: [
        UiButton(
          onPressed: _saveAndExit,
          prefix: const Icon(Icons.check, size: 16),
          child: const Text('SAVE'),
        ),
      ],
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: UiTextField(
                        controller: _searchController,
                        label: 'Search address',
                        onSubmitted: (_) => _search(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    UiIconButton(
                      icon: Icons.search,
                      tooltip: 'Search address',
                      onPressed: _isSearching ? null : _search,
                    ),
                  ],
                ),
                if (_isSearching)
                  const FProgress(semanticsLabel: 'Searching addresses'),
                if (_error != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _error!,
                      style: TextStyle(color: tokens.danger),
                    ),
                  ),
                if (_results.isNotEmpty)
                  ..._results.map(
                    (result) => UiButton(
                      onPressed: () => _selectResult(result),
                      variant: FButtonVariant.ghost,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(result.displayName),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: FlutterMap(
              options: MapOptions(
                initialCenter: _center,
                initialZoom: _payload.zoomLevel,
                minZoom: 1,
                maxZoom: 19,
                onTap: (_, point) => _updatePoint(point),
                onPositionChanged: (position, _) {
                  final zoom = position.zoom;
                  if (MapPayload.isValidZoom(zoom) &&
                      zoom != _payload.zoomLevel) {
                    setState(
                      () => _payload = MapPayload(
                        locationTitle: _payload.locationTitle,
                        address: _payload.address,
                        latitude: _payload.latitude,
                        longitude: _payload.longitude,
                        zoomLevel: zoom,
                      ),
                    );
                  }
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.varian',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _center,
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.location_on,
                        color: tokens.danger,
                        size: 40,
                      ),
                    ),
                  ],
                ),
                const RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: UiTextField(
                    controller: _titleController,
                    label: 'Location Title',
                    onChanged: (value) => setState(
                      () => _payload = MapPayload(
                        locationTitle: value,
                        address: _payload.address,
                        latitude: _payload.latitude,
                        longitude: _payload.longitude,
                        zoomLevel: _payload.zoomLevel,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: UiTextField(
                    controller: _addressController,
                    label: 'Address',
                    onChanged: (value) => setState(
                      () => _payload = MapPayload(
                        locationTitle: _payload.locationTitle,
                        address: value,
                        latitude: _payload.latitude,
                        longitude: _payload.longitude,
                        zoomLevel: _payload.zoomLevel,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
