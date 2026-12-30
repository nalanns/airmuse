import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'screens/connect_screen.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';
import 'session.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final session = Session(Api(http.Client()), DeviceStorage());
  session.load();
  runApp(AirMuseApp(session: session));
}

class AirMuseApp extends StatelessWidget {
  const AirMuseApp({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AirMuse',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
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
