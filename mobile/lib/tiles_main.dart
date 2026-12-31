import 'package:material_ui/material_ui.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'session.dart';
import 'tiles/app.dart';
import 'tiles/room.dart';
import 'tiles/sounds.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final page = Uri.base;
  final socket = Uri(
    scheme: page.isScheme('https') ? 'wss' : 'ws',
    host: page.host,
    port: page.port,
    path: '/ws/room',
  );
  runApp(
    TilesApp(
      room: TileRoom(connect: () => WebSocketChannel.connect(socket), storage: DeviceStorage()),
      sounds: Sounds(),
      code: page.queryParameters['room']?.toUpperCase(),
    ),
  );
}
