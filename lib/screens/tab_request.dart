import 'package:flutter/material.dart';

/// Tab indexes of the bottom navigation.
class MainTab {
  static const today = 0;
  static const history = 1;
  static const routines = 2;
  static const meals = 3;
  static const progress = 4;
  static const settings = 5;
}

/// Anything in the app can ask the shell to switch tabs by setting this.
/// True while the bottom-navigation shell is mounted.
bool mainShellMounted = false;

final ValueNotifier<int?> mainTabRequest = ValueNotifier<int?>(null);

/// Switches to [tab] when the bottom-navigation shell is on screen. Returns
/// false when there is no shell (e.g. a screen shown on its own).
bool requestTab(int tab) {
  if (!mainShellMounted) return false;
  mainTabRequest.value = tab;
  return true;
}
