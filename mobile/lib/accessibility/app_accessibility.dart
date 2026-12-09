import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

/// Accessibility helpers shared by all screens.
class A11y {
  const A11y._();

  static Future<void> announce(String message, {TextDirection direction = TextDirection.ltr}) async {
    try {
      await SemanticsService.announce(message, direction);
    } catch (_) {
      // Announcement is best effort; speech output is the main channel.
    }
  }

  static Future<void> urgent(String message) async {
    await HapticFeedback.heavyImpact();
    await announce(message);
  }

  static Future<void> tap() async {
    await HapticFeedback.selectionClick();
  }

  static const EdgeInsets screenPadding = EdgeInsets.fromLTRB(20, 12, 20, 32);

  static const double minTouchTarget = 56;
}

/// Semantics wrapper for a group of related controls.
class A11yGroup extends StatelessWidget {
  const A11yGroup({
    super.key,
    required this.label,
    required this.child,
    this.hint,
  });

  final String label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: label,
      hint: hint,
      child: child,
    );
  }
}
