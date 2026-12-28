import 'package:flutter/material.dart';

import '../app_version.dart';
import '../theme/tripply_theme.dart';
import '../wrapped/animation/wrapped_animation_page.dart';
import 'onboarding_store.dart';
import 'onboarding_stories.dart';
import 'wrapped_example.dart';
import '../l10n/tripply_strings.dart';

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
          SnackBar(
            content: Text(
              tr('No se pudo guardar la preferencia del tutorial.'),
            ),
          ),
        );
      }
    }
    if (mounted) setState(() => _completed = true);
  }

  Future<void> _openExample() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            WrappedAnimationPage(wrapped: buildExampleWrapped(), example: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget content = switch (_completed) {
      true => widget.child,
      false => OnboardingStories(
        onFinish: _finish,
        saving: _saving,
        onShowExample: _openExample,
      ),
      null => const _BrandedLoading(),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: content,
    );
  }
}

class _BrandedLoading extends StatelessWidget {
  const _BrandedLoading();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      key: const ValueKey('tripply-loading'),
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(colors.primaryContainer, colors.surface, .42)!,
              colors.surface,
            ],
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  gradient: TripplyPalette.heroGradient,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: TripplyPalette.orange.withValues(alpha: .32),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.travel_explore_rounded,
                  color: Colors.white,
                  size: 42,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Tripply',
                style: theme.textTheme.headlineMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 4),
              AppVersionLabel(
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.6,
                  color: colors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
