import 'package:flutter/foundation.dart';

/// Coordinates inspection report lists shown in the inspection and report tabs.
class InspectionReportChangeNotifier extends ChangeNotifier {
  InspectionReportChangeNotifier._();

  static final InspectionReportChangeNotifier instance =
      InspectionReportChangeNotifier._();

  void notifyReportsChanged() => notifyListeners();
}
