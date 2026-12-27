import 'package:material_ui/material_ui.dart';

import '../../data/models/moment.dart';
import '../recap/then_and_now_screen.dart';

/// Unified alias delegating to [ThenAndNowScreen] ("Chụp lại cùng góc & So sánh",
/// V4.0 Section C) so Time Window and Then & Now share ONE consistent flow
/// without duplicate UI or same-photo comparison bugs.
class TimeWindowScreen extends StatelessWidget {
  const TimeWindowScreen({super.key, this.initialAnchorMoment});

  final Moment? initialAnchorMoment;

  @override
  Widget build(BuildContext context) {
    return ThenAndNowScreen(anchorMoment: initialAnchorMoment);
  }
}
