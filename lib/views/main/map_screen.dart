import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:provider/provider.dart';
import '../../controllers/dealers_controller.dart';
import 'package:latlong2/latlong.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_text_styles.dart';
import '../../core/routes/app_routes.dart';
import '../../core/utils/app_data.dart';
import '../../core/utils/layout.dart';
import '../../core/utils/maps_availability.dart';
import '../../models/models.dart';
import '../../widgets/dealer_pin.dart';

/// Live dark-tiled map with the dealer pins from the design.
class MapScreen extends StatelessWidget {
  const MapScreen({super.key, this.showBack = true, this.showSearch = true});

  final bool showBack;
  final bool showSearch;

  @override
  Widget build(BuildContext context) {
    final ctrl = context.watch<DealersController?>();
    final live = ctrl?.client != null;
    if (live) WidgetsBinding.instance.addPostFrameCallback((_) => ctrl!.load());
    final focus = live ? ctrl!.focus : null;
    // A dealer picked in search may be far from the nearby list: add its pin.
    final dealers = live
        ? [...ctrl!.dealers, if (focus != null && !ctrl.dealers.any((d) => d.id == focus.id)) focus]
        : AppData.dealers;
    final center = focus != null ? LatLng(focus.lat, focus.lng) : (live ? ctrl!.center : const LatLng(40.6939, -74.2807));
    // An iOS build without a Maps key would crash on the Google map, so it gets OSM too.
    final google = live && MapsAvailability.googleReady;
    return Stack(
      children: [
        if (google)
          Positioned.fill(
            child: _GoogleDealerMap(dealers: dealers, center: center, located: ctrl!.located, focus: focus),
          ),
        // Demo mode (no API) keeps the OpenStreetMap view, which the screenshot tests use.
        if (!google)
        Positioned.fill(
          child: FlutterMap(
            // Re-centres once the phone's location comes in.
            key: ValueKey(center),
            options: MapOptions(
              initialCenter: center,
              initialZoom: focus != null ? 13 : (live ? 9.5 : 11.2),
              interactionOptions: InteractionOptions(
                flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
              ),
            ),
            children: [
              // OpenStreetMap raster tiles (no API key) inverted to the dark
              // treatment used in the design.
              ColorFiltered(
                colorFilter: const ColorFilter.matrix(<double>[
                  -0.2126,
                  -0.7152,
                  -0.0722,
                  0,
                  255,
                  -0.2126,
                  -0.7152,
                  -0.0722,
                  0,
                  255,
                  -0.2126,
                  -0.7152,
                  -0.0722,
                  0,
                  255,
                  0,
                  0,
                  0,
                  1,
                  0,
                ]),
                child: TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.dandcollection.app',
                  maxNativeZoom: 19,
                  tileBuilder: (context, widget, tile) => widget,
                ),
              ),
              // Flattens the tiles toward the design's near-black basemap.
              IgnorePointer(child: Container(color: AppColors.black.withValues(alpha: 0.42))),
              MarkerLayer(
                markers: [
                  for (final d in dealers)
                    Marker(
                      point: LatLng(d.lat, d.lng),
                      width: 170.w,
                      height: 72.h,
                      alignment: Alignment.topCenter,
                      child: _DealerPin(dealer: d),
                    ),
                  // "Checked-In" tag just under the pin of dealers this user has visited.
                  for (final d in dealers.where((d) => d.checkedIn))
                    Marker(
                      point: LatLng(d.lat, d.lng),
                      width: 110.w,
                      height: 30.h,
                      alignment: Alignment.bottomCenter,
                      child: const _CheckedInTag(),
                    ),
                ],
              ),
              RichAttributionWidget(
                alignment: AttributionAlignment.bottomLeft,
                showFlutterMapAttribution: false,
                attributions: [
                  TextSourceAttribution(
                    '© OpenStreetMap',
                    textStyle: TextStyle(
                      fontSize: 9.sp,
                      color: AppColors.white.withValues(alpha: 0.45),
                    ),
                    onTap: () {},
                  ),
                ],
              ),
            ],
          ),
        ),
        Positioned(
          left: AppLayout.gutter,
          right: AppLayout.gutter,
          top: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.only(top: AppLayout.top(96)),
              child: Row(
                children: [
                  if (showBack) ...[
                    GestureDetector(
                      onTap: () => Navigator.maybePop(context),
                      child: Container(
                        width: 44.w,
                        height: 44.w,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.surface.withValues(alpha: 0.92),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.arrow_back, size: 17.6.sp, color: AppColors.white),
                      ),
                    ),
                    SizedBox(width: 12.w),
                  ],
                  if (showSearch)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => Navigator.pushNamed(context, AppRoutes.mapDealers),
                        child: Container(
                          height: 48.h,
                          padding: EdgeInsets.symmetric(horizontal: 16.w),
                          decoration: BoxDecoration(
                            color: AppColors.surface.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(24.r),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.search, size: 16.sp, color: AppColors.textSecondary),
                              SizedBox(width: 10.w),
                              Text(
                                'Search dealers & shops',
                                style: AppText.bodyDim.copyWith(fontSize: 12.8.sp),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CheckedInTag extends StatelessWidget {
  const _CheckedInTag();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.only(top: 5.h),
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
          decoration: BoxDecoration(
            color: const Color(0xE6101A3A),
            borderRadius: BorderRadius.circular(6.r),
            border: Border.all(color: AppColors.blueLight),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_rounded, size: 13.sp, color: AppColors.blueLight),
              SizedBox(width: 4.w),
              Text('Checked-In', style: AppText.bodySm.copyWith(fontSize: 9.6.sp)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DealerPin extends StatelessWidget {
  const _DealerPin({required this.dealer});

  final Dealer dealer;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pushNamed(context, AppRoutes.mapDealers),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            dealer.displayName,
            maxLines: 1,
            style: AppText.h5.copyWith(
              fontSize: 12.sp,
              fontWeight: FontWeight.w700,
              color: dealer.closed ? AppColors.white.withValues(alpha: 0.55) : null,
              shadows: const [Shadow(color: Colors.black, blurRadius: 6)],
            ),
          ),
          SizedBox(height: 2.h),
          CustomPaint(
            size: DealerPinStyle.size,
            painter: DealerPinPainter(boutique: dealer.boutique, checkedIn: dealer.checkedIn),
          ),
        ],
      ),
    );
  }
}

/// Google's map for signed-in use: dark style, one pin per dealer. Closed dealers are faded
/// and the ones this user has checked in at are blue. Tapping a pin's label opens the list.
class _GoogleDealerMap extends StatefulWidget {
  const _GoogleDealerMap({required this.dealers, required this.center, required this.located, this.focus});

  final List<Dealer> dealers;
  final LatLng center;
  final bool located;

  /// A dealer picked in search: the map flies there and opens its pin.
  final Dealer? focus;

  @override
  State<_GoogleDealerMap> createState() => _GoogleDealerMapState();
}

class _GoogleDealerMapState extends State<_GoogleDealerMap> {
  gm.GoogleMapController? _map;

  /// Pin images by look: "boutique-checkedIn". Empty until drawn; the default pin shows meanwhile.
  final Map<String, gm.BitmapDescriptor> _pins = {};

  @override
  void initState() {
    super.initState();
    _loadPins();
  }

  Future<void> _loadPins() async {
    for (final boutique in [false, true]) {
      for (final checkedIn in [false, true]) {
        final pin = await DealerPinBitmaps.get(boutique: boutique, checkedIn: checkedIn);
        if (!mounted) return;
        setState(() => _pins['$boutique-$checkedIn'] = pin);
      }
    }
  }

  gm.BitmapDescriptor _pinFor(Dealer d) =>
      _pins['${d.boutique}-${d.checkedIn}'] ??
      gm.BitmapDescriptor.defaultMarkerWithHue(d.checkedIn ? gm.BitmapDescriptor.hueAzure : gm.BitmapDescriptor.hueOrange);

  gm.LatLng get _center => gm.LatLng(widget.center.latitude, widget.center.longitude);

  @override
  void didUpdateWidget(_GoogleDealerMap old) {
    super.didUpdateWidget(old);
    // Centre on the phone once, when its location first comes in; the 2-minute check-in refreshes
    // after that would otherwise pull the map back while the user is looking elsewhere.
    final focus = widget.focus;
    if (focus != null && !identical(focus, old.focus)) {
      _flyTo(focus);
    } else if (focus == null && !old.located && widget.located) {
      _map?.animateCamera(gm.CameraUpdate.newLatLngZoom(_center, 9.5));
    }
  }

  gm.MarkerId _idOf(Dealer d) => gm.MarkerId('${d.id ?? d.name}');

  Future<void> _flyTo(Dealer d) async {
    final map = _map;
    if (map == null) return;
    await map.animateCamera(gm.CameraUpdate.newLatLngZoom(gm.LatLng(d.lat, d.lng), 13));
    // The marker exists after this frame's rebuild.
    WidgetsBinding.instance.addPostFrameCallback((_) => _map?.showMarkerInfoWindow(_idOf(d)));
  }

  @override
  void dispose() {
    _map?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(target: _center, zoom: widget.located ? 9.5 : 4),
      style: _darkMapStyle,
      myLocationEnabled: widget.located,
      myLocationButtonEnabled: false,
      mapToolbarEnabled: false,
      zoomControlsEnabled: false,
      onMapCreated: (controller) {
        _map = controller;
        if (widget.focus != null) _flyTo(widget.focus!);
      },
      markers: {
        for (final d in widget.dealers)
          gm.Marker(
            markerId: _idOf(d),
            position: gm.LatLng(d.lat, d.lng),
            icon: _pinFor(d),
            infoWindow: gm.InfoWindow(
              title: d.boutique ? '${d.displayName} · Boutique' : d.displayName,
              snippet: [d.address, d.distance].where((s) => s.isNotEmpty).join(' · '),
              onTap: () => Navigator.pushNamed(context, AppRoutes.mapDealers),
            ),
          ),
      },
    );
  }
}

// Google's "night" look, close to the design's near-black basemap.
const _darkMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#1d1d20"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8a8a8f"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#121214"}]},
  {"featureType": "administrative", "elementType": "geometry.stroke", "stylers": [{"color": "#3a3a3e"}]},
  {"featureType": "poi", "stylers": [{"visibility": "off"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#2c2c30"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#3a3a3f"}]},
  {"featureType": "transit", "stylers": [{"visibility": "off"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0e1116"}]}
]
''';
