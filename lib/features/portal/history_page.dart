import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/portal.dart';
import '../../shared/widgets.dart';
import 'common.dart';

class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageFrame(
        title: 'Mis asistencias',
        child: AsyncBody<AttendanceHistory>(
          value: ref.watch(myAttendancesProvider),
          onRetry: () => ref.invalidate(myAttendancesProvider),
          builder: HistoryList.new,
        ),
      );
}
