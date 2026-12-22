import 'package:flutter/material.dart';

import 'onboarding_store.dart';
import 'onboarding_stories.dart';

class OnboardingGate extends StatefulWidget {
  const OnboardingGate({super.key, required this.child, this.store});

  final Widget child;
  final OnboardingStore? store;

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  late final _store = widget.store ?? OnboardingStore();
  bool? _completed;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var completed = false;
    try {
      completed = await _store.isCompleted();
    } catch (_) {
      // The tutorial is available even when the local preference cannot be read.
    }
    if (mounted) setState(() => _completed = completed);
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _store.complete();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo guardar la preferencia del tutorial.'),
          ),
        );
      }
    }
    if (mounted) setState(() => _completed = true);
  }

  @override
  Widget build(BuildContext context) => switch (_completed) {
    true => widget.child,
    false => OnboardingStories(onFinish: _finish, saving: _saving),
    null => const Scaffold(body: Center(child: CircularProgressIndicator())),
  };
}
