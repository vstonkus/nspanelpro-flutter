import 'package:flutter/material.dart';

import '../cards/camera_card.dart';
import '../cards/env.dart';
import '../util/doorbell.dart';

/// The door camera over everything while the [doorbell] rings; a tap anywhere
/// closes it. Not in the tree otherwise, so the camera costs nothing.
class DoorbellOverlay extends StatelessWidget {
  const DoorbellOverlay({
    super.key,
    required this.doorbell,
    required this.camera,
    required this.env,
    this.fetch,
  });
  final Doorbell doorbell;
  final String camera;
  final PanelEnv env;
  final FrameFetch? fetch;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: doorbell.ringing,
    builder: (context, ringing, _) => !ringing
        ? const SizedBox.shrink()
        : Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: doorbell.dismiss,
              // Above the navigator there is no Material for the text.
              child: Material(
                color: Colors.black,
                child: LayoutBuilder(
                  builder: (context, box) => CameraCard(
                    env: env,
                    fetch: fetch,
                    config: {
                      'entity': camera,
                      'fit': 'contain',
                      'height': box.maxHeight,
                      'interval': 0.5,
                    },
                  ),
                ),
              ),
            ),
          ),
  );
}
