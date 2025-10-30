import 'package:flutter/material.dart';

class HeaderButtonsWidget extends StatelessWidget {
  const HeaderButtonsWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8.0),
      child: Row(
        children: [
          ElevatedButton(onPressed: () {}, child: const Text('设置')),
          const SizedBox(width: 8),
          ElevatedButton(onPressed: () {}, child: const Text('扫描')),
          const SizedBox(width: 8),
          PopupMenuButton<String>(
            onSelected: (value) {},
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'option1', child: Text('选项1')),
              const PopupMenuItem(value: 'option2', child: Text('选项2')),
            ],
            child: ElevatedButton(onPressed: null, child: const Text('更多')),
          ),
        ],
      ),
    );
  }
}
