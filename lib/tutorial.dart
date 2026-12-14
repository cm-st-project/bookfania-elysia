import 'package:flutter/material.dart';
import 'package:testapp3/components/read_aloud.dart';
import 'package:testapp3/components/reading_cat.dart';
import 'package:testapp3/util/constants.dart';
import 'package:testapp3/util/read_aloud.dart';

class _TutorialStep {
  final IconData icon;
  final Color color;
  final String title;
  final String text;

  const _TutorialStep(this.icon, this.color, this.title, this.text);
}

/// A short "How to play" guide. Pops when it is finished or skipped.
class TutorialPage extends StatefulWidget {
  const TutorialPage({super.key});

  static Future<void> show(BuildContext context) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const TutorialPage(),
    ),
  );

  @override
  State<TutorialPage> createState() => _TutorialPageState();
}

class _TutorialPageState extends State<TutorialPage> {
  static const _steps = [
    _TutorialStep(
      Icons.search_rounded,
      Constants.blush,
      'Find a book',
      'Tap Books and type a title or author you like.',
    ),
    _TutorialStep(
      Icons.star_rounded,
      Color(0xFFF6DFA4),
      'Save it and give it stars',
      'Tap Add To Library, then pick how many stars it gets.',
    ),
    _TutorialStep(
      Icons.quiz_rounded,
      Constants.sage,
      'Take a quiz',
      'Open a book and tap Start Quiz to show what you know.',
    ),
    _TutorialStep(
      Icons.local_fire_department_rounded,
      Constants.sky,
      'Earn points and keep your streak',
      'Finish a quiz each day to earn XP points and grow your streak.',
    ),
  ];

  final _controller = PageController();
  int _index = 0;

  bool get _isLast => _index == _steps.length - 1;

  void _goTo(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Constants.butter, Constants.surfaceAlt],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 18),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'How to play',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: Constants.ink,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text(
                            'Skip',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: PageView.builder(
                        controller: _controller,
                        itemCount: _steps.length,
                        onPageChanged: (i) {
                          ReadAloud.instance.stop();
                          setState(() => _index = i);
                        },
                        itemBuilder: (_, i) => _buildStep(i),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildDots(),
                    const SizedBox(height: 16),
                    _buildButtons(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep(int index) {
    final step = _steps[index];
    final title = '${index + 1}. ${step.title}';
    final readId = 'tutorial-$index';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      decoration: BoxDecoration(
        color: Constants.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: Constants.border),
      ),
      child: Center(
        // Scrolls on small phones or with large system text.
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              SizedBox(
                width: 290,
                height: 210,
                child: Stack(
                  children: [
                    const Center(child: ReadingCat(size: 210)),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        width: 84,
                        height: 84,
                        decoration: BoxDecoration(
                          color: step.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Constants.surface,
                            width: 4,
                          ),
                        ),
                        child: Icon(step.icon, size: 44, color: Constants.ink),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              ReadAloudText(
                title,
                id: readId,
                part: 0,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 27,
                  fontWeight: FontWeight.w800,
                  color: Constants.ink,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: 14),
              ReadAloudText(
                step.text,
                id: readId,
                part: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  color: Constants.ink,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              ReadAloudButton(
                id: readId,
                parts: [title, step.text],
                label: 'Read to me',
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDots() {
    return Semantics(
      label: 'Step ${_index + 1} of ${_steps.length}',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < _steps.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: i == _index ? 30 : 12,
              height: 12,
              margin: const EdgeInsets.symmetric(horizontal: 5),
              decoration: BoxDecoration(
                color: i == _index ? Constants.cocoa : Constants.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildButtons() {
    const textStyle = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
    );
    return Row(
      children: [
        if (_index > 0) ...[
          Expanded(
            child: OutlinedButton(
              onPressed: () => _goTo(_index - 1),
              style: OutlinedButton.styleFrom(
                foregroundColor: Constants.ink,
                backgroundColor: Constants.surface,
                minimumSize: const Size.fromHeight(56),
                side: const BorderSide(color: Constants.outline),
                shape: shape,
              ),
              child: const Text('Back', style: textStyle),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          flex: 2,
          child: ElevatedButton(
            onPressed:
                () => _isLast ? Navigator.pop(context) : _goTo(_index + 1),
            style: ElevatedButton.styleFrom(
              backgroundColor: Constants.cocoa,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(56),
              shape: shape,
            ),
            child: Text(_isLast ? "Let's read!" : 'Next', style: textStyle),
          ),
        ),
      ],
    );
  }
}
