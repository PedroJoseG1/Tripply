import 'package:flutter/material.dart';

class OnboardingStories extends StatefulWidget {
  const OnboardingStories({
    super.key,
    required this.onFinish,
    required this.saving,
  });

  final VoidCallback onFinish;
  final bool saving;

  @override
  State<OnboardingStories> createState() => _OnboardingStoriesState();
}

class _OnboardingStoriesState extends State<OnboardingStories>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _pages = PageController();
  late final AnimationController _progress;
  int _index = 0;
  bool _moving = false;

  bool get _autoplay =>
      !MediaQuery.of(context).disableAnimations &&
      !MediaQuery.of(context).accessibleNavigation;

  static const _stories = [
    _Story(
      title: 'Tu año, en un viaje',
      description:
          'Redescubre los destinos que visitaste y reúne tus recuerdos en un Wrapped anual.',
      icon: Icons.explore_outlined,
      colors: [Color(0xFF0D4747), Color(0xFF071F2C)],
      accent: Color(0xFF8EE6C2),
    ),
    _Story(
      title: 'Tus fotos cuentan la historia',
      description:
          'Si autorizas el acceso a tu galería, Tripply utiliza las fechas, ubicaciones y álbumes para detectar tus viajes. También puedes añadirlos a mano.',
      icon: Icons.photo_library_outlined,
      colors: [Color(0xFF6D4821), Color(0xFF301D17)],
      accent: Color(0xFFFFCF85),
    ),
    _Story(
      title: 'Elige tu Wrapped',
      description:
          'Selecciona el año, revisa tus viajes y guarda tus destinos. En próximas versiones podrás compartir tu recorrido animado con kilómetros, horas y número de viajes.',
      icon: Icons.route_outlined,
      colors: [Color(0xFF263F80), Color(0xFF141E42)],
      accent: Color(0xFFA9C9FF),
    ),
    _Story(
      title: 'Tus recuerdos se quedan contigo',
      description:
          'Tus fotografías y viajes se analizan y guardan en tu dispositivo, sin servidores de Tripply. Para identificar destinos, el geocodificador del sistema puede consultar nombres o coordenadas en Internet.',
      icon: Icons.lock_outline,
      colors: [Color(0xFF523467), Color(0xFF20162E)],
      accent: Color(0xFFE2C2FF),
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
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: AnimatedBuilder(
                  animation: _progress,
                  builder: (context, child) => Row(
                    children: [
                      for (var index = 0; index < _stories.length; index++) ...[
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
                              backgroundColor: Colors.white24,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 16, 0),
                child: Row(
                  children: [
                    const Text(
                      'Tripply',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: widget.saving ? null : _finish,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Omitir'),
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
                      child: _StoryContent(story: _stories[index]),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _index == 0 || widget.saving
                          ? null
                          : () => _go(_index - 1),
                      tooltip: 'Anterior',
                      icon: const Icon(Icons.arrow_back_rounded),
                      color: Colors.white,
                      disabledColor: Colors.white24,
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
                          backgroundColor: story.accent,
                          foregroundColor: story.colors.last,
                          minimumSize: const Size.fromHeight(54),
                        ),
                        child: Text(
                          last ? 'Empezar' : 'Siguiente',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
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
  });
  final String title;
  final String description;
  final IconData icon;
  final List<Color> colors;
  final Color accent;
}

class _StoryContent extends StatelessWidget {
  const _StoryContent({required this.story});
  final _Story story;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (constraints.maxHeight - 32).clamp(0, double.infinity),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .10),
                border: Border.all(color: story.accent.withValues(alpha: .4)),
                borderRadius: BorderRadius.circular(40),
              ),
              child: Icon(story.icon, size: 74, color: story.accent),
            ),
            const SizedBox(height: 32),
            Text(
              story.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 32,
                fontWeight: FontWeight.bold,
                height: 1.15,
                letterSpacing: -.7,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              story.description,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 17,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
