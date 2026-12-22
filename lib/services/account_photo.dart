import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

typedef FetchPhoto = Future<Uint8List?> Function(String address);

Uri? googlePhoto(String address) {
  final uri = Uri.tryParse(
    address.replaceFirst(RegExp(r'=s\d+(-c)?$'), '=s400-c'),
  );
  final known =
      uri != null &&
      uri.scheme == 'https' &&
      uri.host.endsWith('.googleusercontent.com');
  return known ? uri : null;
}

Future<Uint8List?> fetchGooglePhoto(String address) async {
  final uri = googlePhoto(address);
  if (uri == null) return null;
  try {
    final response = await http.get(uri).timeout(const Duration(seconds: 20));
    final picture =
        response.statusCode == 200 &&
        (response.headers['content-type'] ?? '').startsWith('image/');
    return picture ? response.bodyBytes : null;
  } on SocketException catch (error) {
    debugPrint('Profile picture was not loaded: ${error.message}');
  } on http.ClientException catch (error) {
    debugPrint('Profile picture was not loaded: ${error.message}');
  } on TimeoutException {
    debugPrint('Profile picture took too long');
  }
  return null;
}
