import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'screens/sos_active_screen.dart';
import 'screens/sos_sent_screen.dart';
import 'screens/sos_confirmation_screen.dart';
import 'screens/settings_screen.dart';
import 'models/sos_message.dart';
import 'foundation/application/relayx_runtime.dart';
import 'foundation/application/local_sos_envelope_factory.dart';
import 'foundation/identity/installation_identity_provider.dart';
import 'foundation/contracts/network_status_monitor.dart';
import 'foundation/contracts/connectivity_status_monitor.dart';
import 'foundation/testing/debug_drill_controller.dart';
import 'widgets/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await AppTheme.loadPreferences();
  } catch (_) {
    // Keep the default theme if preferences are unavailable.
  }

  RelayxRuntime? runtime;
  DebugDrillController? drillController;
  if (!kIsWeb) {
    try {
      final createdRuntime = await RelayxRuntime.createDefault();
      runtime = createdRuntime;
      await createdRuntime.start();
    } catch (error) {
      // Keep the UI available if native storage, permissions, or radios fail.
      debugPrint('[Main] runtime startup failed: $error');
    }
  }
  if (kDebugMode) {
    try {
      drillController = await DebugDrillController.create(
        localOriginId: runtime?.localOriginId ?? 'relayx-debug-local-origin',
      );
    } catch (_) {
      debugPrint('[Main] debug drill mode unavailable');
    }
  }

  // Lock to portrait for emergency usability
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Immersive dark status bar
  SystemChrome.setSystemUIOverlayStyle(
    SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.backgroundDark,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(SignalLostApp(
    runtime: runtime,
    networkStatusMonitor: ConnectivityStatusMonitor(),
    drillController: drillController,
  ));
}

class SignalLostApp extends StatelessWidget {
  const SignalLostApp({
    super.key,
    this.homeBuilder,
    this.envelopeFactory,
    this.activeSosBuilder,
    this.runtime,
    this.networkStatusMonitor,
    this.drillController,
  });

  /// Optional screen composition seam for widget tests and host integration.
  final WidgetBuilder? homeBuilder;
  final LocalSosEnvelopeFactory? envelopeFactory;
  final Widget Function(BuildContext, ConfirmedSosMessage)? activeSosBuilder;
  final RelayxRuntime? runtime;
  final NetworkStatusMonitor? networkStatusMonitor;
  final DebugDrillController? drillController;

  static final _installationIdentityProvider = InstallationIdentityProvider(
    store: SharedPreferencesInstallationIdentityStore(),
  );

  LocalSosEnvelopeFactory get _localSosEnvelopeFactory =>
      runtime?.envelopeFactory ??
      envelopeFactory ??
      LocalSosEnvelopeFactory(
        identityProvider: _installationIdentityProvider,
        policy: const SosV1MessagePolicy(
          expiresAfter: Duration(minutes: 5),
          ttlSeconds: 300,
          hopLimit: 8,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        AppTheme.displayTheme,
        AppTheme.selectedAccent,
      ]),
      builder: (context, _) => MaterialApp(
        title: 'RelayX',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.displayTheme.value == RelayxThemeMode.light
            ? AppTheme.lightTheme
            : AppTheme.darkTheme,

        // Named routes for clean navigation
        initialRoute: '/',
        routes: {
          '/': (context) =>
              homeBuilder?.call(context) ??
              HomeScreen(
                blePort: runtime?.bleAdapter,
                nearbyPort: runtime?.nearbyAdapter,
                networkStatusMonitor: networkStatusMonitor,
                outbox: runtime?.storage.outbox,
                localOriginId: runtime?.localOriginId,
                envelopeFactory:
                  (runtime == null && !kIsWeb) ? null : _localSosEnvelopeFactory,
              ),
          '/settings': (context) => SettingsScreen(
                drillController: drillController,
                localKeyFingerprint: runtime?.localPublicKeyFingerprint,
              ),
        },
        onGenerateRoute: (settings) {
          if (settings.name == '/sos-confirm') {
            final message = settings.arguments as SosMessage;
            return MaterialPageRoute(
              builder: (context) => SosConfirmationScreen(
                message: message,
                envelopeFactory: _localSosEnvelopeFactory,
              ),
            );
          }
          if (settings.name == '/sos-active') {
            final argument = settings.arguments;
            if (argument is ConfirmedSosMessage) {
              return MaterialPageRoute(
                builder: (context) {
                  final custom = activeSosBuilder?.call(context, argument);
                  if (custom != null) return custom;
                  if (runtime == null && !kIsWeb) {
                    return SosActiveScreen(
                      message: argument.legacyMessage,
                      protocolEnvelope: argument.envelope,
                    );
                  }
                  return SosSentScreen(
                    message: argument.legacyMessage,
                    protocolEnvelope: argument,
                    onConfirmedSos: runtime == null
                        ? null
                        : (confirmed) async {
                            await runtime!.localPublisher.publish(confirmed);
                          },
                  );
                },
              );
            }
            // Keep callers using the old route argument operational while new
            // confirmation flow passes the paired v1 envelope.
            if (argument is SosMessage) {
              return MaterialPageRoute(
                builder: (context) => SosActiveScreen(message: argument),
              );
            }
            if (argument == null) {
              return MaterialPageRoute(
                builder: (context) => const SosActiveScreen(),
              );
            }
          }
          return null;
        },
      ),
    );
  }
}
