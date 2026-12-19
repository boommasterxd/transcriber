import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/platform.dart';
import '../../../../state/processing_controller.dart';

/// Provides the shared lifecycle for views that own a processing run.
mixin ProcessingControllerLifecycle<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  late final ProcessingController processingController;
  final processingOwner = Object();

  AppLifecycleListener? _pendingStart;

  void startProcessing();

  @override
  void initState() {
    super.initState();
    processingController = ref.read(processingControllerProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Desktop file handoffs can show the window without activating it.
      // Waiting for keyboard focus would leave the import pending indefinitely.
      if (isDesktop ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        _startOnce();
      } else {
        _pendingStart = AppLifecycleListener(onResume: _startOnce);
      }
    });
  }

  void _startOnce() {
    _pendingStart?.dispose();
    _pendingStart = null;
    if (mounted && ModalRoute.of(context)?.isCurrent == true) {
      startProcessing();
    }
  }

  @override
  void dispose() {
    _pendingStart?.dispose();
    discardProcessing();
    super.dispose();
  }

  void discardProcessing() {
    unawaited(
      processingController.discardCurrent(owner: processingOwner).catchError((
        Object _,
      ) {
        // A closed route cannot present errors; cache cleanup retries later.
      }),
    );
  }
}
