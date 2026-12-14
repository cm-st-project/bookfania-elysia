import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:testapp3/components/read_aloud.dart';
import 'package:testapp3/components/reading_cat.dart';
import 'package:testapp3/util/constants.dart';
import 'package:testapp3/util/tutorial_store.dart';

/// One short tip. [icon] matches the button or picture on the real page.
class GuideTip {
  final IconData icon;
  final String text;

  const GuideTip(this.icon, this.text);
}

/// The kid-friendly tutorial for each page.
enum PageGuide {
  quests('Quests', [
    GuideTip(Icons.task_alt_rounded, 'Finish quizzes to fill up each quest.'),
    GuideTip(Icons.schedule_rounded, 'The clock shows when new quests come.'),
    GuideTip(
      Icons.local_fire_department_rounded,
      'Do a quiz every day to keep your streak.',
    ),
  ]),
  friends('Friends', [
    GuideTip(Icons.person_add_alt_1_rounded, 'Tap Add to find a friend.'),
    GuideTip(Icons.touch_app_rounded, 'Tap a friend to see their page.'),
    GuideTip(
      Icons.shield_outlined,
      'Only add people you know in real life. Ask a grown-up if you are not sure.',
    ),
  ]),
  books('Books', [
    GuideTip(Icons.search_rounded, 'Type a title or author, then tap Search.'),
    GuideTip(Icons.touch_app_rounded, 'Tap the book you like.'),
  ]),
  chats('Chats', [
    GuideTip(Icons.touch_app_rounded, 'Tap a friend to send a message.'),
    GuideTip(
      Icons.shield_outlined,
      'Never share your address, school, phone number, or password.',
    ),
    GuideTip(
      Icons.volunteer_activism_rounded,
      'If a message makes you feel bad, tell a grown-up.',
    ),
  ]),
  profile('Your Profile', [
    GuideTip(Icons.edit, 'Tap Edit Profile to pick your animal and name.'),
    GuideTip(Icons.trending_up_rounded, 'See your level and your streak.'),
    GuideTip(Icons.menu_book, 'Scroll down to see your saved books.'),
  ]),
  leagues('Leagues', [
    GuideTip(Icons.quiz_rounded, 'Take quizzes to earn points this week.'),
    GuideTip(
      Icons.emoji_events_outlined,
      'Finish the week in the top 5 to move up.',
    ),
    GuideTip(Icons.bolt_rounded, 'Practice rivals are pretend players.'),
  ]),
  book('This Book', [
    GuideTip(
      Icons.library_add_outlined,
      'Tap Add To Library to save it and give it stars.',
    ),
    GuideTip(Icons.quiz_outlined, 'Read it? Tap Start Quiz!'),
    GuideTip(Icons.visibility_outlined, 'Look Inside opens some of its pages.'),
  ]),
  savedBook('Your Saved Book', [
    GuideTip(Icons.star_rounded, 'Scroll down to see the stars and review.'),
    GuideTip(Icons.quiz_outlined, 'Tap Start Quiz to take a quiz on it.'),
  ]),
  review('Save a Book', [
    GuideTip(Icons.star_rounded, 'Tap the stars. 5 stars means you loved it!'),
    GuideTip(Icons.edit, 'Write what you liked. You can skip this.'),
    GuideTip(Icons.check_circle_outline, 'Tap Save when you are done.'),
  ]),
  library('Your Library', [
    GuideTip(Icons.touch_app_rounded, 'Tap a book to open it.'),
    GuideTip(Icons.edit, 'Tap Edit review to change your stars or words.'),
  ]),
  quizBuilder('Quiz Builder', [
    GuideTip(Icons.tune_rounded, 'Pick how hard. Choose a grade near yours.'),
    GuideTip(Icons.format_list_numbered_rounded, 'Pick how many questions.'),
    GuideTip(Icons.play_arrow_rounded, 'Scroll down and tap Start Quiz.'),
  ]),
  quiz('Quiz Time', [
    GuideTip(Icons.touch_app_rounded, 'Tap the answer you think is right.'),
    GuideTip(
      Icons.arrow_forward_rounded,
      'Tap Next. On the last question, tap Finish.',
    ),
    GuideTip(Icons.flag_outlined, 'Looks wrong? Tap the flag to tell us.'),
  ]),
  quizResult('Quiz Results', [
    GuideTip(Icons.emoji_events_outlined, 'See your score and your XP points.'),
    GuideTip(Icons.fact_check_outlined, 'Scroll down to check each answer.'),
  ]),
  addFriend('Add a Friend', [
    GuideTip(
      Icons.search_rounded,
      'Type your friend’s code or name, then tap Search.',
    ),
    GuideTip(Icons.touch_app_rounded, 'Tap them, then add them on their page.'),
    GuideTip(Icons.shield_outlined, 'Only add people you know in real life.'),
  ]),
  chat('Messages', [
    GuideTip(Icons.send_rounded, 'Type your message, then tap send.'),
    GuideTip(
      Icons.shield_outlined,
      'Never share your address, school, phone number, or password.',
    ),
    GuideTip(
      Icons.volunteer_activism_rounded,
      'Feel bad about a message? Stop and tell a grown-up.',
    ),
  ]),
  readerProfile('Reader Page', [
    GuideTip(Icons.trending_up_rounded, 'See their level and books.'),
    GuideTip(Icons.chat, 'Tap Message to chat with a friend you know.'),
    GuideTip(
      Icons.more_vert,
      'Tap the three dots to block or report someone.',
    ),
  ]),
  editProfile('Edit Profile', [
    GuideTip(Icons.pets_rounded, 'Tap an animal to make it your picture.'),
    GuideTip(
      Icons.shield_outlined,
      'Pick a fun name, not your full real name.',
    ),
    GuideTip(
      Icons.warning_amber_rounded,
      'Tap Save when done. Ask a grown-up before you tap Delete.',
    ),
  ]),
  signIn('Signing In', [
    GuideTip(Icons.family_restroom_rounded, 'Ask a grown-up to help you.'),
    GuideTip(
      Icons.login_rounded,
      'Already have an account? Use the same way you signed up.',
    ),
    GuideTip(Icons.lock_outline_rounded, 'Keep your password a secret.'),
  ]),
  createAccount('Make an Account', [
    GuideTip(Icons.family_restroom_rounded, 'Ask a grown-up to help you.'),
    GuideTip(
      Icons.shield_outlined,
      'Pick a fun name, not your full real name.',
    ),
    GuideTip(Icons.lock_outline_rounded, 'Keep your password a secret.'),
  ]);

  final String title;
  final List<GuideTip> tips;

  const PageGuide(this.title, this.tips);

  Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Constants.surface,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _GuideSheet(guide: this),
  );
}

class _GuideSheet extends StatelessWidget {
  final PageGuide guide;

  const _GuideSheet({required this.guide});

  String get _readId => 'guide-${guide.name}';

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Scrolls on small phones or with large system text.
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const ReadingCat(size: 88),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ReadAloudText(
                            guide.title,
                            id: _readId,
                            part: 0,
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: Constants.ink,
                              height: 1.15,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ReadAloudButton(
                          id: _readId,
                          parts: [
                            guide.title,
                            for (final tip in guide.tips) tip.text,
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    for (var i = 0; i < guide.tips.length; i++)
                      _buildTip(guide.tips[i], i + 1),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: Constants.cocoa,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(56),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: const Text(
                'Got it!',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTip(GuideTip tip, int part) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(
              color: Constants.blush,
              shape: BoxShape.circle,
            ),
            child: Icon(tip.icon, size: 28, color: Constants.ink),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: ReadAloudText(
              tip.text,
              id: _readId,
              part: part,
              style: const TextStyle(
                fontSize: 18,
                color: Constants.ink,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A "?" button that opens the page's guide. With [autoShow], the guide also
/// opens by itself the first time an account visits the page on this device.
class PageHelpButton extends StatefulWidget {
  final PageGuide guide;
  final bool autoShow;

  const PageHelpButton(this.guide, {super.key, this.autoShow = true});

  @override
  State<PageHelpButton> createState() => _PageHelpButtonState();
}

class _PageHelpButtonState extends State<PageHelpButton> {
  @override
  void initState() {
    super.initState();
    if (widget.autoShow) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showOnce());
    }
  }

  Future<void> _showOnce() async {
    final String? uid;
    try {
      uid = FirebaseAuth.instance.currentUser?.uid;
    } catch (_) {
      return; // Firebase is not set up, for example in widget tests.
    }
    final page = widget.guide.name;
    if (uid == null || await TutorialStore.hasSeen(uid, page: page)) return;
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    await widget.guide.show(context);
    await TutorialStore.markSeen(uid, page: page);
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'How this page works',
    icon: const Icon(Icons.help_outline_rounded, color: Constants.ink),
    onPressed: () => widget.guide.show(context),
  );
}
