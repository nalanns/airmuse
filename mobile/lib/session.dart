import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'qr.dart';

abstract class Storage {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class DeviceStorage implements Storage {
  final _preferences = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _preferences.getString(key);

  @override
  Future<void> write(String key, String? value) =>
      value == null ? _preferences.remove(key) : _preferences.setString(key, value);
}

class Session extends ChangeNotifier {
  Session(this.api, this._storage);

  final Api api;
  final Storage _storage;
  String? username;
  String? pendingLogin;
  bool loaded = false;

  bool get connected => api.server != null;
  bool get signedIn => username != null;

  Future<void> load() async {
    api.server = await _storage.read('server');
    api.token = await _storage.read('token');
    username = api.token == null ? null : await _storage.read('username');
    loaded = true;
    notifyListeners();
  }

  Future<void> connect(QrLink link) async {
    if (link.server != api.server) {
      await _forgetAccount();
      api.server = link.server;
      await _storage.write('server', link.server);
    }
    pendingLogin = link.loginCode;
    notifyListeners();
  }

  Future<void> signIn(String name, String password, {required bool create}) async {
    final (token, user) = await api.signIn(name, password, create: create);
    api.token = token;
    username = user;
    await _storage.write('token', token);
    await _storage.write('username', user);
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await api.signOut();
    } on ApiException {
      debugPrint('The server did not confirm the sign-out.');
    }
    await _forgetAccount();
    notifyListeners();
  }

  Future<void> expire() async {
    await _forgetAccount();
    notifyListeners();
  }

  String? takePendingLogin() {
    final code = pendingLogin;
    pendingLogin = null;
    return code;
  }

  Future<void> _forgetAccount() async {
    api.token = null;
    username = null;
    pendingLogin = null;
    await _storage.write('token', null);
    await _storage.write('username', null);
  }
}
