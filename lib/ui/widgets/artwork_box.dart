import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../models/track.dart';
import '../../theme/app_theme.dart';

class ArtworkBox extends StatelessWidget {
  const ArtworkBox({
    super.key,
    required this.track,
    this.size = 50,
    this.borderRadius = 10,
  });

  final Track track;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppTheme.elevatedColor,
          border: Border.all(color: AppTheme.borderColor, width: 0.8),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        child: _buildImage(),
      ),
    );
  }

  Widget _buildImage() {
    final localPath = track.localArtworkPath;
    if (localPath != null &&
        localPath.isNotEmpty &&
        File(localPath).existsSync()) {
      return Image.file(
        File(localPath),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackIcon(),
      );
    }
    final netUrl = track.artworkUrl;
    if (netUrl != null && netUrl.startsWith('http')) {
      return Image.network(
        netUrl,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _fallbackIcon(),
      );
    }
    return _fallbackIcon();
  }

  Widget _fallbackIcon() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.elevatedColor, AppTheme.surfaceColor],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.graphic_eq_rounded,
          color: AppTheme.accentColor,
          size: size * 0.48,
        ),
      ),
    );
  }
}
