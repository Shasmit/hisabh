import 'package:flutter/material.dart';
import 'package:nepali_date_picker/nepali_date_picker.dart' as np;

import '../../utils/calendar.dart';
import '../../utils/formatters.dart';

/// A date picker in whichever calendar the user reads dates in.
///
/// Both branches take and return ordinary [DateTime]s — the Bikram Sambat
/// picker converts at the boundary only. Callers never see a [NepaliDateTime],
/// so nothing downstream has to care which calendar is switched on.
Future<DateTime?> pickAppDate({
  required BuildContext context,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) async {
  if (!context.calendar.isNepali) {
    return showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: last,
    );
  }
  final picked = await np.showMaterialDatePicker(
    context: context,
    initialDate: toBikramSambat(initial),
    firstDate: toBikramSambat(first),
    lastDate: toBikramSambat(last),
  );
  return picked == null ? null : fromBikramSambat(picked);
}
