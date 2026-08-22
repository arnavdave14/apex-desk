import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';

class UniversalImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;

  static final Map<String, Uint8List> _bytesCache = {};

  const UniversalImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit,
    this.errorBuilder,
  });

  static Uint8List? _getOrDecodeBase64(String dataUri) {
    if (_bytesCache.containsKey(dataUri)) {
      return _bytesCache[dataUri];
    }
    try {
      final parts = dataUri.split(',');
      if (parts.length > 1) {
        final bytes = base64Decode(parts.last);
        _bytesCache[dataUri] = bytes;
        return bytes;
      }
    } catch (_) {}
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (url.startsWith('http')) {
      return Image.network(
        url,
        key: ValueKey(url),
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: errorBuilder,
      );
    } else if (url.startsWith('data:image')) {
      final bytes = _getOrDecodeBase64(url);
      if (bytes != null) {
        return Image.memory(
          bytes,
          key: ValueKey(url.length > 100 ? url.substring(0, 100) : url),
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: errorBuilder,
        );
      }
    }

    // Otherwise assume local file path
    return Image.file(
      File(url),
      key: ValueKey(url),
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: errorBuilder,
    );
  }
}
