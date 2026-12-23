import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// How long a finger rests before it counts as a hold. Flutter's own 500 ms
/// is most of the wait for a long-press page, so it is shorter here; a tap on
/// a wall panel is around 100 ms, well clear of it.
const holdTime = Duration(milliseconds: 350);

/// A long press after [holdTime]. Goes around the [GestureDetector] with the
/// card's other gestures; they settle it between them as if they were one.
class Hold extends StatelessWidget {
  const Hold({super.key, required this.onHold, required this.child});
  final VoidCallback? onHold;
  final Widget child;

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    behavior: HitTestBehavior.opaque,
    gestures: {
      if (onHold != null)
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
              () => LongPressGestureRecognizer(duration: holdTime),
              (r) => r.onLongPress = onHold,
            ),
    },
    child: child,
  );
}
