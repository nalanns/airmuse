class QrLink {
  const QrLink({required this.server, this.loginCode, this.roomCode});

  final String server;
  final String? loginCode;
  final String? roomCode;

  static QrLink? parse(String? text) {
    final uri = Uri.tryParse(text?.trim() ?? '');
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https')) || uri.host.isEmpty) {
      return null;
    }
    final login = uri.queryParameters['login'];
    final room = uri.queryParameters['room'];
    if (login == null && room == null) return null;
    return QrLink(server: uri.origin, loginCode: login, roomCode: room);
  }
}
