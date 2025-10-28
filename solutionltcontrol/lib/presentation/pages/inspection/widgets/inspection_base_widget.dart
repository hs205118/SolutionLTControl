import 'package:flutter/widgets.dart';

import '../../../../services/communication/multi_comm_manager.dart';

abstract class InspectionBaseWidget extends StatefulWidget {
  final MultiCommManager multi;

  const InspectionBaseWidget({super.key, required this.multi});
}

abstract class InspectionBaseWidgetState<T extends InspectionBaseWidget>
    extends State<T> {}
