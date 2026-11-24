import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/api_config.dart';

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
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      return errorBuilder != null
          ? errorBuilder!(context, Exception('Empty image URL'), null)
          : SizedBox(width: width, height: height);
    }

    if (trimmed.startsWith('/')) {
      final fullUrl = '${ApiConfig.baseUrl}$trimmed';
      return Image.network(
        fullUrl,
        key: ValueKey(fullUrl),
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: errorBuilder,
      );
    } else if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Image.network(
        trimmed,
        key: ValueKey(trimmed),
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: errorBuilder,
      );
    } else if (trimmed.startsWith('data:image')) {
      final bytes = _getOrDecodeBase64(trimmed);
      if (bytes != null) {
        return Image.memory(
          bytes,
          key: ValueKey(trimmed.length > 100 ? trimmed.substring(0, 100) : trimmed),
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: errorBuilder,
        );
      }
    } else if (trimmed.startsWith('assets/')) {
      return Image.asset(
        trimmed,
        key: ValueKey(trimmed),
        width: width,
        height: height,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: errorBuilder,
      );
    }

    // Otherwise assume local file path (check existence first)
    if (!kIsWeb) {
      final file = File(trimmed);
      if (file.existsSync()) {
        return Image.file(
          file,
          key: ValueKey(trimmed),
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: errorBuilder,
        );
      }
    }

    return errorBuilder != null
        ? errorBuilder!(context, Exception('Image file not found: $trimmed'), null)
        : SizedBox(width: width, height: height);
  }
}
