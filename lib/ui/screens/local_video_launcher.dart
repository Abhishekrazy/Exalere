import 'package:flutter/material.dart';

import '../../services/local_media_service.dart';
import 'main_screen.dart';
import 'player_screen.dart';

/// Direct-to-player host for a local file passed on the command line (for
/// example opening a video from a USB drive on Windows). The first frame is the
/// player itself; Back on this root player opens the app on its Offline tab.
class LocalVideoLauncher extends StatelessWidget {
  const LocalVideoLauncher({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final item = LocalVideoItem.fromFilePath(path);
    final source = item.toStreamSource(path);
    return PlayerScreen(
      mediaItem: item.toMediaItem(),
      streamSource: source,
      availableSources: [source],
      onRootBack: () {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => const MainScreen(initialIndex: 5),
          ),
        );
      },
    );
  }
}
