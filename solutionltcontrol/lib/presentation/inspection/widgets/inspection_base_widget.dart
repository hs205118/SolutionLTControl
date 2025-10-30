import 'package:flutter/widgets.dart';

abstract class InspectionBaseWidget extends StatefulWidget {
  const InspectionBaseWidget({super.key});
}

abstract class InspectionBaseWidgetState<T extends InspectionBaseWidget>
    extends State<T> {}
