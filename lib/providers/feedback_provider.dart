import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../ui/glyphs.dart';
import '../ui/press_surface.dart';

@immutable
class AppFeedbackBanner {
  const AppFeedbackBanner({
    required this.id,
    required this.message,
    this.tone = StatusChipTone.success,
    this.glyph = AppGlyphs.check,
  });

  final int id;
  final String message;
  final StatusChipTone tone;
  final Glyph glyph;
}

class FeedbackNotifier extends Notifier<AppFeedbackBanner?> {
  Timer? _dismissTimer;
  int _seq = 0;

  @override
  AppFeedbackBanner? build() {
    ref.onDispose(() => _dismissTimer?.cancel());
    return null;
  }

  void show(
    String message, {
    StatusChipTone tone = StatusChipTone.success,
    Glyph glyph = AppGlyphs.check,
    Duration duration = const Duration(milliseconds: 2400),
  }) {
    _dismissTimer?.cancel();
    _seq += 1;
    final currentId = _seq;
    state = AppFeedbackBanner(
      id: currentId,
      message: message,
      tone: tone,
      glyph: glyph,
    );
    _dismissTimer = Timer(duration, () {
      if (state?.id == currentId) {
        state = null;
      }
    });
  }

  void dismiss() {
    _dismissTimer?.cancel();
    state = null;
  }
}

final appFeedbackProvider =
    NotifierProvider<FeedbackNotifier, AppFeedbackBanner?>(
      FeedbackNotifier.new,
    );
