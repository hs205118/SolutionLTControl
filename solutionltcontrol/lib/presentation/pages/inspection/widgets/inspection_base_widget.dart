import 'package:flutter/widgets.dart';

import '../../../../services/communication/multi_comm_manager.dart';

abstract class InspectionBaseWidget extends StatefulWidget {
  const InspectionBaseWidget({super.key});
}

abstract class InspectionBaseWidgetState<T extends InspectionBaseWidget>
    extends State<T> {}
