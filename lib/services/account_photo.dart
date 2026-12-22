import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

const _maxPhotoBytes = 5 * 1024 * 1024;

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

Future<Uint8List?> _download(http.Client client, Uri uri) async {
  final response = await client.send(http.Request('GET', uri));
  final picture =
      response.statusCode == 200 &&
      (response.headers['content-type'] ?? '').startsWith('image/');
  if (!picture) return null;
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in response.stream) {
    if (bytes.length + chunk.length > _maxPhotoBytes) return null;
    bytes.add(chunk);
  }
  return bytes.takeBytes();
}

Future<Uint8List?> fetchGooglePhoto(
  String address, {
  http.Client Function() connect = http.Client.new,
}) async {
  final uri = googlePhoto(address);
  if (uri == null) return null;
  final client = connect();
  try {
    return await _download(client, uri).timeout(const Duration(seconds: 20));
  } on SocketException catch (error) {
    debugPrint('Profile picture was not loaded: ${error.message}');
  } on http.ClientException catch (error) {
    debugPrint('Profile picture was not loaded: ${error.message}');
  } on TimeoutException {
    debugPrint('Profile picture took too long');
  } finally {
    client.close();
  }
  return null;
}
