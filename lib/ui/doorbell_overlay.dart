import 'package:flutter/material.dart';

import '../cards/camera_card.dart';
import '../cards/env.dart';
import '../util/door_link.dart';
import '../util/doorbell.dart';
import 'doorbell_view.dart';

/// The door that rings, over everything. Not in the tree otherwise, so the
/// camera costs nothing.
class DoorbellOverlay extends StatelessWidget {
  const DoorbellOverlay({
    super.key,
    required this.bells,
    required this.env,
    required this.open,
    this.microphone,
    this.fetch,
  });
  final Doorbells bells;
  final PanelEnv env;
  final DoorLinkOpener open;
  final Future<void> Function(bool needed)? microphone;
  final FrameFetch? fetch;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DoorbellConfig?>(
    valueListenable: bells.showing,
    builder: (context, bell, _) => bell == null
        ? const SizedBox.shrink()
        : Positioned.fill(
            child: DoorbellView(
              key: ValueKey(bell.entity),
              bell: bell,
              bells: bells,
              env: env,
              open: open,
              microphone: microphone,
              fetch: fetch,
            ),
          ),
  );
}
