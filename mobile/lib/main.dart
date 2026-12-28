import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'screens/connect_screen.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session(Api(http.Client()), DeviceStorage());
  session.load();
  runApp(AirMuseApp(session: session));
}

const amber = Color(0xFFFFB547);
const teal = Color(0xFF4FD1C5);
const ink = Color(0xFF13151D);
const card = Color(0xFF1E2130);
const muted = Color(0xFFA3A9B8);

class AirMuseApp extends StatelessWidget {
  const AirMuseApp({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final colors = ColorScheme.fromSeed(
      seedColor: amber,
      brightness: Brightness.dark,
      primary: amber,
      onPrimary: ink,
      surface: ink,
    );
    return MaterialApp(
      title: 'AirMuse',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: colors, scaffoldBackgroundColor: ink),
      home: ListenableBuilder(
        listenable: session,
        builder: (context, _) {
          if (!session.loaded) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          if (!session.connected) return ConnectScreen(session: session);
          if (!session.signedIn) return SignInScreen(session: session);
          return HomeScreen(session: session);
        },
      ),
    );
  }
}
