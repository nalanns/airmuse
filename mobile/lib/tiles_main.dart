import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'session.dart';
import 'tiles/app.dart';
import 'tiles/room.dart';
import 'tiles/songs.dart';
import 'tiles/sounds.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final page = Uri.base;
  final socket = Uri(
    scheme: page.isScheme('https') ? 'wss' : 'ws',
    host: page.host,
    port: page.port,
    path: '/ws/room',
  );
  final session = Session(Api(http.Client()), DeviceStorage());
  try {
    await session.load();
  } on Object catch (error) {
    debugPrint('The saved account could not be read: $error');
  }
  session.api.server = page.origin;
  runApp(
    TilesApp(
      room: TileRoom(connect: () => WebSocketChannel.connect(socket), storage: DeviceStorage()),
      sounds: Sounds(),
      songs: () => fetchSongs(session.api.token),
      session: session,
      code: page.queryParameters['room']?.toUpperCase(),
    ),
  );
}
