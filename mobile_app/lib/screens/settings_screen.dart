import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import '../foundation/testing/debug_drill_controller.dart';
import 'incoming_sos_feed_screen.dart';
import 'sos_queue_screen.dart';
import '../widgets/app_theme.dart';

/// Settings screen — manage all permissions required by RelayX.
///
/// Mesh transport permissions (any ONE is enough to send SOS):
///   • Bluetooth Low Energy (BLE) — relay transport
///   • Google Nearby Connections — replaceable peer transport (not Wi-Fi Direct)
///                   Android: ACCESS_WIFI_STATE + CHANGE_WIFI_STATE
///                            + location permission on older Android versions
///                   iOS:     Platform support depends on Nearby Connections plugin
///
/// Location permission (REQUIRED for SOS GPS payload):
///   • Android: ACCESS_FINE_LOCATION
///   • iOS: NSLocationWhenInUseUsageDescription
///
/// Background mode (OPTIONAL — improves relay coverage):
///   • Android: FOREGROUND_SERVICE + RECEIVE_BOOT_COMPLETED
///   • iOS: Background Modes → bluetooth-central + location
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.drillController,
    this.localKeyFingerprint,
  });

  final DebugDrillController? drillController;
  final Future<String> Function()? localKeyFingerprint;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Mock toggle state — replace with real platform calls in production
  bool _bluetoothEnabled = true;
  bool _wifiDirectEnabled = false; // starts off — requires explicit grant
  bool _locationEnabled = true;
  bool _backgroundEnabled = false;
  bool _isDrillRunning = false;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) _refreshPermissionStates();
  }

  Future<void> _refreshPermissionStates() async {
    try {
      final location = await Permission.location.status;
      final bluetooth = await Permission.bluetoothScan.status;
      final nearby = await Permission.nearbyWifiDevices.status;
      if (!mounted) return;
      setState(() {
        _locationEnabled = location.isGranted;
        _bluetoothEnabled = bluetooth.isGranted;
        _wifiDirectEnabled = nearby.isGranted;
      });
    } catch (_) {}
  }

  Future<void> _enablePermission(Permission permission) async {
    final status = await permission.request();
    if (!mounted) return;
    if (status.isPermanentlyDenied) {
      await openAppSettings();
      return;
    }
    await _refreshPermissionStates();
  }

  Future<void> _enableBluetooth() async {
    await _enablePermission(Permission.bluetoothScan);
    await _enablePermission(Permission.bluetoothConnect);
    await _enablePermission(Permission.bluetoothAdvertise);
  }

  Future<void> _enableNearby() async {
    await _enablePermission(Permission.nearbyWifiDevices);
  }

  Future<void> _enableLocation() async {
    await _enablePermission(Permission.location);
  }

  /// SOS can fire if at least one mesh transport + location are enabled
  bool get _canSendSos =>
      (_bluetoothEnabled || _wifiDirectEnabled) && _locationEnabled;

  /// Both mesh channels active = maximum relay coverage
  bool get _isDualMesh => _bluetoothEnabled && _wifiDirectEnabled;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  // ── Mesh Transport ─────────────────────────────────────
                  _buildSectionLabel('MESH TRANSPORT'),
                  const SizedBox(height: 4),
                  _buildSectionNote(
                    'At least one transport must be active to send SOS.',
                  ),
                  const SizedBox(height: 10),

                  // Bluetooth card
                  _buildToggleCard(
                    icon: Icons.bluetooth_rounded,
                    title: 'Bluetooth',
                    subtitle: 'BLE mesh transport — short range, low power',
                    badgeLabel: 'MESH',
                    value: _bluetoothEnabled,
                    onChanged: (v) => setState(() => _bluetoothEnabled = v),
                    actionLabel: _bluetoothEnabled ? null : 'ENABLE BLUETOOTH',
                    onAction: _bluetoothEnabled ? null : _enableBluetooth,
                    permNote: 'Android: BLUETOOTH_CONNECT + BLUETOOTH_SCAN\n'
                        'iOS: NSBluetoothAlwaysUsageDescription',
                  ),
                  const SizedBox(height: 10),

                  // Nearby Connections card
                  _buildToggleCard(
                    icon: Icons.wifi_tethering_rounded,
                    title: 'Nearby Connections',
                    subtitle:
                        'Google peer-to-peer transport over available radios',
                    badgeLabel: 'NEARBY',
                    badgeColor: AppTheme.wifiBlue,
                    value: _wifiDirectEnabled,
                    onChanged: (v) => setState(() => _wifiDirectEnabled = v),
                    actionLabel:
                        _wifiDirectEnabled ? null : 'ENABLE WI-FI DIRECT',
                    onAction: _wifiDirectEnabled ? null : _enableNearby,
                    permNote: 'Android: Nearby Wi-Fi / Bluetooth permissions\n'
                        '+ location permission on older Android versions',
                    highlightColor: AppTheme.wifiBlue,
                  ),

                  // Dual-mesh badge when both are on
                  if (_isDualMesh) ...[
                    const SizedBox(height: 10),
                    _buildDualMeshBanner(),
                  ],

                  const SizedBox(height: 20),

                  // ── Location ───────────────────────────────────────────
                  _buildSectionLabel('LOCATION'),
                  const SizedBox(height: 4),
                  _buildSectionNote(
                    'GPS coordinates are embedded in every SOS broadcast.',
                  ),
                  const SizedBox(height: 10),
                  _buildToggleCard(
                    icon: Icons.gps_fixed_rounded,
                    title: 'Location / GPS',
                    subtitle: 'Embeds coordinates in SOS payload',
                    value: _locationEnabled,
                    onChanged: (v) => setState(() => _locationEnabled = v),
                    actionLabel:
                        _locationEnabled ? null : 'GRANT LOCATION ACCESS',
                    onAction: _locationEnabled ? null : _enableLocation,
                    permNote: 'Android: ACCESS_FINE_LOCATION\n'
                        'iOS: NSLocationWhenInUseUsageDescription',
                  ),

                  const SizedBox(height: 20),

                  // ── Background ─────────────────────────────────────────
                  _buildSectionLabel('BACKGROUND'),
                  const SizedBox(height: 4),
                  _buildSectionNote(
                    'Optional — keeps relay active when app is minimised.',
                  ),
                  const SizedBox(height: 10),
                  _buildToggleCard(
                    icon: Icons.notifications_active_rounded,
                    title: 'Background Mode',
                    subtitle: 'Relay SOS signals while app is closed',
                    value: _backgroundEnabled,
                    onChanged: (v) => setState(() => _backgroundEnabled = v),
                    permNote:
                        'Android: FOREGROUND_SERVICE + RECEIVE_BOOT_COMPLETED\n'
                        'iOS: Background Modes → bluetooth-central + location',
                  ),

                  const SizedBox(height: 24),

                  _buildSectionLabel('APPEARANCE'),
                  const SizedBox(height: 10),
                  ValueListenableBuilder<RelayxThemeMode>(
                    valueListenable: AppTheme.displayTheme,
                    builder: (context, mode, _) =>
                        SegmentedButton<RelayxThemeMode>(
                      segments: const [
                        ButtonSegment<RelayxThemeMode>(
                          value: RelayxThemeMode.system,
                          icon: Icon(Icons.phone_android_outlined),
                          label: Text('System'),
                        ),
                        ButtonSegment<RelayxThemeMode>(
                          value: RelayxThemeMode.light,
                          icon: Icon(Icons.light_mode_outlined),
                          label: Text('Light'),
                        ),
                        ButtonSegment<RelayxThemeMode>(
                          value: RelayxThemeMode.dark,
                          icon: Icon(Icons.dark_mode_outlined),
                          label: Text('Dark'),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (selection) {
                        AppTheme.setDisplayTheme(selection.first);
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<bool>(
                    valueListenable: AppTheme.showGrid,
                    builder: (context, gridVisible, _) => SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      minVerticalPadding: 10,
                      title: const Text('Subtle Grid Background'),
                      value: gridVisible,
                      onChanged: AppTheme.setGridVisible,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<RelayxCardDensity>(
                    valueListenable: AppTheme.cardDensity,
                    builder: (context, density, _) =>
                        SegmentedButton<RelayxCardDensity>(
                      segments: const [
                        ButtonSegment<RelayxCardDensity>(
                          value: RelayxCardDensity.compact,
                          label: Text('Compact'),
                        ),
                        ButtonSegment<RelayxCardDensity>(
                          value: RelayxCardDensity.comfortable,
                          label: Text('Comfortable'),
                        ),
                      ],
                      selected: {density},
                      onSelectionChanged: (selection) {
                        AppTheme.setCardDensity(selection.first);
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  _buildSectionNote('ACCENT COLOR'),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<RelayxAccent>(
                    valueListenable: AppTheme.selectedAccent,
                    builder: (context, selected, _) => Row(
                      children: [
                        for (final accent in const [
                          RelayxAccent.crimson,
                          RelayxAccent.amber,
                          RelayxAccent.slate,
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 14),
                            child: Tooltip(
                              message: accent.name,
                              child: InkWell(
                                onTap: () => AppTheme.setAccent(accent),
                                customBorder: const CircleBorder(),
                                child: Semantics(
                                  button: true,
                                  selected: selected == accent,
                                  label: '${accent.name} accent',
                                  child: Container(
                                    width: 34,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: AppTheme.accentColorFor(accent),
                                      border: Border.all(
                                        color: selected == accent
                                            ? AppTheme.textPrimary
                                            : AppTheme.borderColor,
                                        width: selected == accent ? 3 : 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // ── About ──────────────────────────────────────────────
                  _buildSectionLabel('ABOUT'),
                  const SizedBox(height: 10),
                  _buildInfoCard(
                    icon: Icons.info_outline_rounded,
                    title: 'RelayX v1.0.0',
                    subtitle: 'Emergency mesh SOS — no internet required',
                  ),
                  _buildInfoCard(
                    icon: Icons.security_rounded,
                    title: 'Data Privacy',
                    subtitle:
                        'All signals are end-to-end encrypted. No server storage.',
                  ),
                  _buildInfoCard(
                    icon: Icons.hub_rounded,
                    title: 'Dual Mesh Protocol',
                    subtitle:
                        'BLE and Nearby Connections are separate replaceable adapters.',
                  ),

                  _buildDeviceIdentityCard(),

                  if (kDebugMode && widget.drillController != null) ...[
                    const SizedBox(height: 14),
                    _buildSectionLabel('DRILL MODE'),
                    const SizedBox(height: 6),
                    _buildSectionNote(
                      'Debug only. Uses a bundled fixture with synthetic 0.0, 0.0 coordinates and in-memory radio fakes. No GPS or live radio is used.',
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isDrillRunning
                            ? null
                            : () => _runDrill(incoming: true),
                        icon: const Icon(Icons.call_received_rounded),
                        label: const Text('Simulate Incoming Test SOS'),
                      ),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _isDrillRunning
                            ? null
                            : () => _runDrill(incoming: false),
                        icon: const Icon(Icons.north_east_rounded),
                        label: const Text('Simulate Outbound Test SOS'),
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),
                  _buildStatusSummary(),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceIdentityCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: ListTile(
        leading: Icon(Icons.fingerprint_rounded, color: AppTheme.textSecondary),
        title: const Text('Device Identity'),
        subtitle: const Text('View local Ed25519 public-key fingerprint'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _showDeviceIdentity,
      ),
    );
  }

  Future<void> _showDeviceIdentity() async {
    final fingerprintFuture = widget.localKeyFingerprint?.call();
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Device Identity'),
        content: fingerprintFuture == null
            ? const Text('Local key fingerprint is unavailable.')
            : FutureBuilder<String>(
                future: fingerprintFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const SizedBox(
                      height: 48,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return const Text('Local key fingerprint is unavailable.');
                  }
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SHA-256 of the public Ed25519 key'),
                      const SizedBox(height: 10),
                      SelectableText(
                        snapshot.data!,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                      const SizedBox(height: 10),
                      const Text('Private key material is never displayed.'),
                    ],
                  );
                },
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _runDrill({required bool incoming}) async {
    final controller = widget.drillController;
    if (controller == null) return;
    setState(() => _isDrillRunning = true);
    try {
      if (incoming) {
        await controller.simulateIncoming();
      } else {
        await controller.simulateOutbound();
      }
      if (!mounted) return;
      setState(() => _isDrillRunning = false);
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => incoming
              ? IncomingSosFeedScreen(
                  outbox: controller.outbox,
                  localOriginId: controller.localOriginId,
                )
              : SosQueueScreen(
                  outbox: controller.outbox,
                  localOriginId: controller.localOriginId,
                ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDrillRunning = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The local SOS drill could not run.')),
      );
    }
  }

  // ── Back header ────────────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.surfaceCard,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Icon(
                Icons.arrow_back_ios_new_rounded,
                color: AppTheme.textSecondary,
                size: 16,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Text(
            'SETTINGS',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              letterSpacing: 4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label,
      style: TextStyle(
        color: AppTheme.textMuted,
        fontSize: 10,
        letterSpacing: 3,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _buildSectionNote(String text) {
    return Text(
      text,
      style: TextStyle(
        color: AppTheme.textMuted,
        fontSize: 11,
        letterSpacing: 0.3,
      ),
    );
  }

  // ── Permission toggle card ─────────────────────────────────────────────────
  Widget _buildToggleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    String? badgeLabel,
    Color? badgeColor,
    Color? highlightColor,
    String? actionLabel,
    VoidCallback? onAction,
    String? permNote,
  }) {
    final activeColor = highlightColor ?? AppTheme.successGreen;
    final stateColor = value ? activeColor : AppTheme.sosRed;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: value
              ? AppTheme.borderColor
              : AppTheme.sosRed.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: stateColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: stateColor, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (badgeLabel != null) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: _buildBadge(
                                badgeLabel,
                                badgeColor ?? AppTheme.successGreen,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: onChanged,
                activeThumbColor: activeColor,
                inactiveThumbColor: AppTheme.textMuted,
                inactiveTrackColor: AppTheme.disabledGrey,
              ),
            ],
          ),

          // Platform permission manifest note
          if (permNote != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.backgroundDark,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Text(
                permNote,
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 10,
                  letterSpacing: 0.3,
                  height: 1.6,
                  fontFamily: 'Courier',
                ),
              ),
            ),
          ],

          // Action button when permission is not granted
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: ElevatedButton(
                onPressed: onAction,
                style: ElevatedButton.styleFrom(
                  backgroundColor: highlightColor ?? AppTheme.sosRed,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  actionLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 1,
        ),
      ),
    );
  }

  // ── Dual mesh active banner ────────────────────────────────────────────────
  Widget _buildDualMeshBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.successGreen.withValues(alpha: 0.08),
            AppTheme.wifiBlue.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.successGreen.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(Icons.hub_rounded, color: AppTheme.successGreen, size: 16),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: const TextStyle(fontSize: 11),
                children: [
                  TextSpan(
                    text: 'DUAL MESH ACTIVE ',
                    style: TextStyle(
                      color: AppTheme.successGreen,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.5,
                    ),
                  ),
                  TextSpan(
                    text:
                        '— BLE and Nearby Connections transports are available. '
                        'Radio behavior requires physical-device testing.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Static info card ───────────────────────────────────────────────────────
  Widget _buildInfoCard({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.textMuted, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    )),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11,
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── System-wide readiness summary ──────────────────────────────────────────
  Widget _buildStatusSummary() {
    final String message;
    final Color color;
    final IconData icon;

    if (_canSendSos && _isDualMesh) {
      message = 'All systems ready. Dual mesh active — maximum coverage.';
      color = AppTheme.successGreen;
      icon = Icons.check_circle_outline_rounded;
    } else if (_canSendSos) {
      message = 'SOS ready. Enable Nearby Connections for another transport.';
      color = AppTheme.warningOrange;
      icon = Icons.info_outline_rounded;
    } else {
      message =
          'Enable at least one mesh transport + location to activate SOS.';
      color = AppTheme.sosRed;
      icon = Icons.error_outline_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
