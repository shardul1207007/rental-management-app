import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';

class NetworkImageThumbnail extends StatelessWidget {
  const NetworkImageThumbnail({
    super.key,
    required this.imageUrl,
    this.width = 92,
    this.height = 92,
    this.borderRadius = 12,
    this.caption,
  });

  final String imageUrl;
  final double width;
  final double height;
  final double borderRadius;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _FullScreenImageViewer(
            imageUrl: imageUrl,
            caption: caption,
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: CachedNetworkImage(
          imageUrl: imageUrl,
          width: width,
          height: height,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            width: width,
            height: height,
            color: AppTheme.creamSubtle,
            child: const Center(
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          errorWidget: (_, __, ___) => Container(
            width: width,
            height: height,
            color: AppTheme.creamSubtle,
            child: const Icon(
              Icons.broken_image_outlined,
              color: AppTheme.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}

class _FullScreenImageViewer extends StatelessWidget {
  const _FullScreenImageViewer({
    required this.imageUrl,
    this.caption,
  });

  final String imageUrl;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.navyDeep,
      appBar: AppBar(
        backgroundColor: AppTheme.navyDeep,
        foregroundColor: AppTheme.creamWhite,
        title: Text(caption ?? 'Document / Photo'),
      ),
      body: Center(
        child: InteractiveViewer(
          minScale: 0.5,
          maxScale: 4.0,
          child: CachedNetworkImage(
            imageUrl: imageUrl,
            fit: BoxFit.contain,
            placeholder: (_, __) =>
                const CircularProgressIndicator(color: AppTheme.creamWhite),
            errorWidget: (_, __, ___) => const Icon(
              Icons.broken_image_outlined,
              color: AppTheme.creamWhite,
              size: 48,
            ),
          ),
        ),
      ),
    );
  }
}
