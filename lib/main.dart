// Minimal reproducible example for an uncaught CanvasKitError from
// vector_graphics' useHtmlRenderObject() on Flutter web / CanvasKit.
//
// Bug signature (browser console):
//   CanvasKitError: Failed to create CPU-based surface:
//     Canvas with id [object HTMLCanvasElement] was not found.
//   thrown building VectorGraphic, from useHtmlRenderObject()'s
//   picture.toImageSync(1, 1) probe.
//
// Repro: flutter run -d chrome, then from Splash tap "Open Intro". The first
// SvgPicture build crashes its subtree. The WebGL-failure trigger (which
// occurs organically on Safari/WebKit in production) is simulated
// deterministically in web/index.html — see README.md.

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CanvasKit SVG crash repro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}

// ---------------------------------------------------------------------------
// Splash — full-bleed PNG background, single button into Intro.
// Mirrors the production CityBackground + Logo + "Get started" layout.
// ---------------------------------------------------------------------------
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/background.png',
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
          ),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'CanvasKit SVG crash repro',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const IntroScreen(),
                          ),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Open Intro'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Intro — 3-story carousel mirroring the production IntroScreen.
//
// Renders one of three SVGs via SvgPicture.asset at constraints.maxWidth.
// The first SvgPicture built triggers vector_graphics' useHtmlRenderObject()
// probe, which is where the uncaught CanvasKitError escapes. A 5-second
// AnimationController cycles _storyIndex 0→1→2→0, matching the production
// intro carousel.
// ---------------------------------------------------------------------------
class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen>
    with SingleTickerProviderStateMixin {
  static const _storyAssets = <String>[
    'assets/intro_1.svg',
    'assets/intro_2.svg',
    'assets/intro_3.svg',
  ];

  late final AnimationController _storyTimer;
  int _storyIndex = 0;

  @override
  void initState() {
    super.initState();
    _storyTimer = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 5),
    )..addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        setState(() {
          _storyIndex = (_storyIndex + 1) % _storyAssets.length;
        });
        _storyTimer
          ..reset()
          ..forward();
      }
    });
    _storyTimer.forward();
  }

  @override
  void dispose() {
    _storyTimer.dispose();
    super.dispose();
  }

  void _previousStory() {
    setState(() {
      _storyIndex =
          (_storyIndex - 1 + _storyAssets.length) % _storyAssets.length;
    });
    _storyTimer
      ..reset()
      ..forward();
  }

  void _nextStory() {
    setState(() {
      _storyIndex = (_storyIndex + 1) % _storyAssets.length;
    });
    _storyTimer
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Story progress bars (one per story, mirrors production).
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: List.generate(_storyAssets.length, (i) {
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: AnimatedBuilder(
                        animation: _storyTimer,
                        builder: (context, _) {
                          final value = i < _storyIndex
                              ? 1.0
                              : i == _storyIndex
                              ? _storyTimer.value
                              : 0.0;
                          return LinearProgressIndicator(value: value);
                        },
                      ),
                    ),
                  );
                }),
              ),
            ),
            // Story image: SVG rasterized at viewport width. This is the
            // load-bearing piece. Tap left/right to navigate stories manually.
            Expanded(
              child: LayoutBuilder(
                builder: (_, constraints) {
                  return Stack(
                    children: [
                      Center(
                        child: SvgPicture.asset(
                          _storyAssets[_storyIndex],
                          width: constraints.maxWidth,
                        ),
                      ),
                      Positioned.fill(
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: _previousStory,
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: _nextStory,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Story ${_storyIndex + 1} / ${_storyAssets.length}  '
              '(tap left/right to step)',
              style: const TextStyle(color: Colors.black54),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Back'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const OnboardingScreen(),
                          ),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Open Onboarding'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Onboarding — 3-step "stepper" with FractionalTranslation 300ms animation.
// Mirrors the production LVStepper. A small intro_1.svg per step adds some
// texture pressure without dominating.
// ---------------------------------------------------------------------------
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  static const _stepAssets = <String>[
    'assets/intro_1.svg',
    'assets/intro_2.svg',
    'assets/intro_3.svg',
  ];

  late final AnimationController _stepAnim;
  int _stepIndex = 0;

  @override
  void initState() {
    super.initState();
    _stepAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _stepAnim.forward();
  }

  @override
  void dispose() {
    _stepAnim.dispose();
    super.dispose();
  }

  void _nextStep() {
    setState(() {
      _stepIndex = (_stepIndex + 1) % _stepAssets.length;
    });
    _stepAnim
      ..reset()
      ..forward();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Onboarding'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),
            Text(
              'Step ${_stepIndex + 1} / ${_stepAssets.length}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: AnimatedBuilder(
                animation: _stepAnim,
                builder: (_, child) {
                  // Mirrors the FractionalTranslation step transition in LVStepper.
                  return FractionalTranslation(
                    translation: Offset(1.0 - _stepAnim.value, 0),
                    child: Opacity(opacity: _stepAnim.value, child: child),
                  );
                },
                child: Center(
                  child: SvgPicture.asset(
                    _stepAssets[_stepIndex],
                    width: 200,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Back to Intro'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _nextStep,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Next step'),
                      ),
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
