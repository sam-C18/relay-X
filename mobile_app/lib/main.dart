import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'screens/sos_active_screen.dart';
import 'screens/sos_confirmation_screen.dart';
import 'screens/settings_screen.dart';
import 'models/sos_message.dart';
import 'foundation/application/relayx_runtime.dart';
import 'foundation/application/local_sos_envelope_factory.dart';
import 'foundation/identity/installation_identity_provider.dart';
import 'widgets/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final runtime = await RelayxRuntime.createDefault();
  try {
    await runtime.start();
  } catch (error) {
    // Keep the emergency UI available if radios are disabled or permissions
    // are denied. Transport status remains available from the app runtime.
    debugPrint('[Main] v1 network startup failed: $error');
  }

  // Lock to portrait for emergency usability
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Immersive dark status bar
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.backgroundDark,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  runApp(SignalLostApp(runtime: runtime));
}

class SignalLostApp extends StatelessWidget {
  const SignalLostApp({
    super.key,
    this.homeBuilder,
    this.envelopeFactory,
    this.activeSosBuilder,
    this.runtime,
  });

  /// Optional screen composition seam for widget tests and host integration.
  final WidgetBuilder? homeBuilder;
  final LocalSosEnvelopeFactory? envelopeFactory;
  final Widget Function(BuildContext, ConfirmedSosMessage)? activeSosBuilder;
  final RelayxRuntime? runtime;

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
    return MaterialApp(
      title: 'SignalLost',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,

      // Named routes for clean navigation
      initialRoute: '/',
      routes: {
        '/': (context) => homeBuilder?.call(context) ?? const HomeScreen(),
        '/settings': (context) => const SettingsScreen(),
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
              builder: (context) =>
                  activeSosBuilder?.call(context, argument) ??
                  SosActiveScreen(
                    message: argument.legacyMessage,
                    protocolEnvelope: argument.envelope,
                    onConfirmedSos: runtime == null
                        ? null
                        : (confirmed) async {
                            await runtime!.localPublisher.publish(confirmed);
                          },
                  ),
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
    );
  }
}
