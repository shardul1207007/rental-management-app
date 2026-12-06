import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

class StorageService {
  StorageService({HttpClient? httpClient})
      : _httpClient = httpClient ?? HttpClient();

  final HttpClient _httpClient;

  static const String _supabaseUrl = 'https://tzonsimqeniuetofsyie.supabase.co';
  static const String _supabasePublishableKey =
      'sb_publishable_SYDY-1ej3rY0XUR_ILSyfA_vNmXPUfG';
  static const String _bucketName = 'Rental files';

  Future<String> uploadXFile({
    required XFile file,
    required String storagePath,
  }) async {
    final bytes = await file.readAsBytes();
    return uploadBytes(
      bytes: bytes,
      storagePath: storagePath,
      contentType: _inferMimeType(file.path),
    );
  }

  Future<List<String>> uploadMultipleXFiles({
    required List<XFile> files,
    required String directoryPath,
  }) async {
    final urls = <String>[];
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final ext = _fileExtension(file.path);
      final url = await uploadXFile(
        file: file,
        storagePath: '$directoryPath/${timestamp}_$i.$ext',
      );
      urls.add(url);
    }
    return urls;
  }

  Future<String> uploadBytes({
    required Uint8List bytes,
    required String storagePath,
    required String contentType,
  }) async {
    final encodedBucket = Uri.encodeComponent(_bucketName);
    final encodedPath = _encodeStoragePath(storagePath);
    final uploadUri = Uri.parse(
      '$_supabaseUrl/storage/v1/object/$encodedBucket/$encodedPath',
    );

    final request = await _httpClient.postUrl(uploadUri);
    request.headers.set('apikey', _supabasePublishableKey);
    request.headers.set('x-upsert', 'true');
    request.headers.set(HttpHeaders.contentTypeHeader, contentType);
    request.contentLength = bytes.length;
    request.add(bytes);

    final response = await request.close();
    final responseBody = await utf8.decodeStream(response);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException(
        'Supabase upload failed (${response.statusCode}): $responseBody',
        uri: uploadUri,
      );
    }

    return '$_supabaseUrl/storage/v1/object/public/$encodedBucket/$encodedPath';
  }

  String _encodeStoragePath(String storagePath) {
    return storagePath
        .split('/')
        .where((segment) => segment.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('/');
  }

  String _fileExtension(String path) {
    final dotIdx = path.lastIndexOf('.');
    if (dotIdx == -1 || dotIdx == path.length - 1) return 'jpg';
    return path.substring(dotIdx + 1).toLowerCase();
  }

  String _inferMimeType(String path) {
    final ext = _fileExtension(path);
    switch (ext) {
      case 'png':
        return 'image/png';
      case 'pdf':
        return 'application/pdf';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }
}