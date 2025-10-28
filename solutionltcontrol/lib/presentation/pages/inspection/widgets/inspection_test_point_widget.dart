import 'package:flutter/widgets.dart';

import 'inspection_base_widget.dart';

class InspectionTestPointWidget extends InspectionBaseWidget {
  const InspectionTestPointWidget({super.key});

  @override
  State<InspectionTestPointWidget> createState() =>
      _InspectionTestPointWidgetState();
}

class _InspectionTestPointWidgetState
    extends InspectionBaseWidgetState<InspectionTestPointWidget> {
  @override
  Widget build(BuildContext context) {
    // TODO: implement build
    return Text("123");
  }
}
