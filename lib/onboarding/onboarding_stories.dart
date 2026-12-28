import 'dart:async';

import 'package:flutter/material.dart';
import '../app_version.dart';
import '../l10n/tripply_strings.dart';
import '../wrapped/music/music_selection.dart';
import 'wrapped_story_preview.dart';

class OnboardingStories extends StatefulWidget {
  const OnboardingStories({
    super.key,
    required this.onFinish,
    required this.saving,
    this.onShowExample,
  });

  final VoidCallback onFinish;
  final bool saving;
  final FutureOr<void> Function()? onShowExample;

  @override
  State<OnboardingStories> createState() => _OnboardingStoriesState();
}

class _OnboardingStoriesState extends State<OnboardingStories>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _pages = PageController();
  late final AnimationController _progress;
  int _index = 0;
  bool _moving = false;
  bool _showingExample = false;

  bool get _autoplay =>
      !_showingExample &&
      !MediaQuery.of(context).disableAnimations &&
      !MediaQuery.of(context).accessibleNavigation;

  static final _stories = [
    const _Story(
      title: 'Tu año, en un viaje',
      description:
          'Redescubre los destinos que visitaste y reúne tus recuerdos en un Wrapped anual.',
      icon: Icons.explore_rounded,
      colors: [Color(0xFFFF9A45), Color(0xFFF2540B), Color(0xFFA92B00)],
      accent: Color(0xFFFFE9D2),
      buttonBackground: Colors.white,
      buttonForeground: Color(0xFFB03500),
    ),
    const _Story(
      title: 'Tus fotos cuentan la historia',
      description:
          'Con tu permiso, Tripply detecta viajes en tu galería. También puedes añadirlos a mano.',
      privacy:
          'No guardamos tus fotos, viajes ni vídeos en servidores de Tripply.',
      connection:
          'El análisis es local. Tu teléfono puede usar Internet para identificar lugares.',
      icon: Icons.lock_rounded,
      colors: [Color(0xFF402112), Color(0xFF1C0E08)],
      accent: Color(0xFFFF9E5E),
      buttonBackground: Color(0xFFFF9E5E),
      buttonForeground: Color(0xFF2A1206),
    ),
    const _Story(
      title: 'Elige tu Wrapped',
      description:
          'Selecciona el año, revisa tus viajes y guarda tus destinos. Después podrás ver tu recorrido animado y exportarlo como vídeo para compartirlo. Si quieres verlo antes, prueba un Wrapped de ejemplo sin dar permisos.',
      icon: Icons.route_rounded,
      colors: [Color(0xFFFFB020), Color(0xFFF27A0A), Color(0xFFBF3D00)],
      accent: Color(0xFFFFF5DC),
      buttonBackground: Colors.white,
      buttonForeground: Color(0xFF9A2A00),
    ),
    _Story(
      title: 'Tus recuerdos se quedan contigo',
      description: MusicSelection.supportsItunes
          ? 'Tus fotos, viajes y vídeos se guardan en tu dispositivo. La búsqueda de música y los anuncios utilizan servicios externos.'
          : 'Tus fotos, viajes y vídeos se guardan en tu dispositivo. Los anuncios utilizan servicios externos.',
      icon: Icons.lock_rounded,
      colors: [Color(0xFF20140F), Color(0xFF3B1E0E)],
      accent: Color(0xFFFF8A4C),
      buttonBackground: Color(0xFFFF8A4C),
      buttonForeground: Color(0xFF241008),
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _progress =
        AnimationController(vsync: this, duration: const Duration(seconds: 12))
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed &&
                _index < _stories.length - 1) {
              _go(_index + 1);
            }
          });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_autoplay && !_progress.isCompleted && !_moving) _progress.forward();
    if (!_autoplay) _progress.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        _autoplay &&
        !_progress.isCompleted &&
        !_moving &&
        !widget.saving) {
      _progress.forward();
    } else {
      _progress.stop();
    }
  }

  @override
  void didUpdateWidget(covariant OnboardingStories oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.saving) _progress.stop();
  }

  void _go(int index) {
    if (_moving ||
        widget.saving ||
        index < 0 ||
        index >= _stories.length ||
        index == _index) {
      return;
    }
    _moving = true;
    _progress.stop();
    _pages
        .animateToPage(
          index,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        )
        .whenComplete(() {
          if (!mounted) return;
          _moving = false;
          if (_autoplay && !widget.saving) _progress.forward();
        });
  }

  void _changed(int index) {
    setState(() => _index = index);
    _progress.reset();
    if (_autoplay && !_moving && !widget.saving) _progress.forward();
  }

  Future<void> _showExample() async {
    final open = widget.onShowExample;
    if (open == null || _showingExample || _moving || widget.saving) return;
    _showingExample = true;
    _progress.stop();
    try {
      await open();
    } finally {
      _showingExample = false;
      if (mounted && _autoplay && !widget.saving && !_progress.isCompleted) {
        _progress.forward();
      }
    }
  }

  void _finish() {
    _progress.stop();
    widget.onFinish();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final story = _stories[_index];
    final last = _index == _stories.length - 1;
    return Scaffold(
      backgroundColor: story.colors.last,
      body: AnimatedContainer(
        duration: const Duration(milliseconds: 280),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: story.colors,
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              top: -100,
              right: -80,
              child: _AmbientGlow(
                size: 280,
                color: story.accent.withValues(alpha: 0.22),
              ),
            ),
            Positioned(
              bottom: 90,
              left: -120,
              child: _AmbientGlow(
                size: 320,
                color: Colors.white.withValues(alpha: 0.09),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                    child: AnimatedBuilder(
                      animation: _progress,
                      builder: (context, child) => Row(
                        children: [
                          for (
                            var index = 0;
                            index < _stories.length;
                            index++
                          ) ...[
                            if (index > 0) const SizedBox(width: 5),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value: index < _index
                                      ? 1
                                      : index == _index
                                      ? _progress.value
                                      : 0,
                                  minHeight: 4,
                                  color: story.accent,
                                  backgroundColor: Colors.white.withValues(
                                    alpha: 0.22,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
                    child: Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: const Icon(
                            Icons.travel_explore_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'Tripply',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Flexible(
                          child: AppVersionLabel(
                            compact: true,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: widget.saving ? null : _finish,
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                            disabledForegroundColor: Colors.white38,
                          ),
                          child: Text(tr('Omitir')),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: _pages,
                      onPageChanged: _changed,
                      itemCount: _stories.length,
                      itemBuilder: (context, index) => LayoutBuilder(
                        builder: (context, constraints) => GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (details) {
                            if (details.localPosition.dx <
                                constraints.maxWidth / 3) {
                              _go(_index - 1);
                            } else if (_index < _stories.length - 1) {
                              _go(_index + 1);
                            }
                          },
                          onLongPressStart: (_) => _progress.stop(),
                          onLongPressEnd: (_) {
                            if (_autoplay &&
                                !_progress.isCompleted &&
                                !widget.saving) {
                              _progress.forward();
                            }
                          },
                          child: _StoryContent(
                            story: _stories[index],
                            preview: index == 1
                                ? WrappedStoryPreview(
                                    progress: _progress,
                                    onTap: widget.onShowExample == null
                                        ? null
                                        : _showExample,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_index == 2 && widget.onShowExample != null) ...[
                          TextButton.icon(
                            onPressed: _showExample,
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.white,
                            ),
                            icon: const Icon(
                              Icons.play_circle_outline_rounded,
                              size: 19,
                            ),
                            label: Text(tr('Ver un Wrapped de ejemplo')),
                          ),
                          const SizedBox(height: 4),
                        ],
                        Row(
                          children: [
                            IconButton(
                              onPressed: _index == 0 || widget.saving
                                  ? null
                                  : () => _go(_index - 1),
                              tooltip: tr('Anterior'),
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.14,
                                ),
                                disabledBackgroundColor: Colors.white
                                    .withValues(alpha: 0.06),
                                foregroundColor: Colors.white,
                                disabledForegroundColor: Colors.white24,
                                minimumSize: const Size(52, 52),
                              ),
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: widget.saving
                                    ? null
                                    : last
                                    ? _finish
                                    : () => _go(_index + 1),
                                style: FilledButton.styleFrom(
                                  backgroundColor: story.buttonBackground,
                                  foregroundColor: story.buttonForeground,
                                  disabledBackgroundColor: Colors.white24,
                                  disabledForegroundColor: Colors.white54,
                                  minimumSize: const Size.fromHeight(56),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                ),
                                child: Text(
                                  last ? tr('Empezar') : tr('Siguiente'),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Story {
  const _Story({
    required this.title,
    required this.description,
    required this.icon,
    required this.colors,
    required this.accent,
    required this.buttonBackground,
    required this.buttonForeground,
    this.privacy,
    this.connection,
  });

  final String title;
  final String description;
  final String? privacy;
  final String? connection;
  final IconData icon;
  final List<Color> colors;
  final Color accent;
  final Color buttonBackground;
  final Color buttonForeground;
}

class _AmbientGlow extends StatelessWidget {
  const _AmbientGlow({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
      ),
    ),
  );
}

class _StoryContent extends StatelessWidget {
  const _StoryContent({required this.story, this.preview});
  final _Story story;
  final Widget? preview;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: preview == null ? 28 : 12,
        vertical: 16,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (preview == null) ...[
              Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withValues(alpha: 0.22),
                      Colors.white.withValues(alpha: 0.05),
                    ],
                  ),
                  border: Border.all(
                    color: story.accent.withValues(alpha: 0.45),
                    width: 1.5,
                  ),
                  borderRadius: BorderRadius.circular(44),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 32,
                      offset: const Offset(0, 18),
                    ),
                  ],
                ),
                child: Icon(story.icon, size: 70, color: story.accent),
              ),
              const SizedBox(height: 34),
            ],
            Text(
              tr(story.title),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: preview == null ? 33 : 27,
                fontWeight: FontWeight.w800,
                height: 1.12,
                letterSpacing: -0.8,
              ),
            ),
            SizedBox(height: preview == null ? 16 : 10),
            Text(
              tr(story.description),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.86),
                fontSize: preview == null ? 16.5 : 15,
                height: preview == null ? 1.5 : 1.35,
              ),
            ),
            if (story.privacy != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: story.accent.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: story.accent.withValues(alpha: .5)),
                ),
                child: Column(
                  children: [
                    Text(
                      tr(story.privacy!),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: story.accent,
                        fontSize: 17,
                        height: 1.25,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      tr(story.connection!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (preview != null) ...[
              const SizedBox(height: 16),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (constraints.maxHeight * .6).clamp(260.0, 480.0),
                ),
                child: AspectRatio(aspectRatio: 1, child: preview),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
