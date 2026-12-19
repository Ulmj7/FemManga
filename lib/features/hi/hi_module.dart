import 'package:flutter/material.dart';

import '../../core/router/app_module.dart';

/// Template for a new bottom-bar icon. Copy this file, change the four
/// values, then add `hiModule` to the list in `lib/app/app_modules.dart`.
final hiModule = TabModule(
  label: 'Hi',
  icon: Icon(Icons.waving_hand_outlined),
  path: '/hi',
  screen: Scaffold(
    body: Center(child: Text('Hi', style: TextStyle(fontSize: 40))),
  ),
);
