import 'package:flutter/widgets.dart';

import 'inspection_base_widget.dart';

class InspectionBaseInfomationWidget extends InspectionBaseWidget {
  const InspectionBaseInfomationWidget({super.key, required super.multi});

  @override
  State<InspectionBaseInfomationWidget> createState() =>
      _InspectionBaseInfomationWidgetState();
}

class _InspectionBaseInfomationWidgetState
    extends InspectionBaseWidgetState<InspectionBaseInfomationWidget> {
  @override
  Widget build(BuildContext context) {
    // TODO: implement build
    throw UnimplementedError();
  }
}
