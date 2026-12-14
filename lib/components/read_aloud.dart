import 'package:flutter/material.dart';
import 'package:testapp3/util/constants.dart';
import 'package:testapp3/util/read_aloud.dart';

/// A speaker button that reads [parts] aloud, or stops if already reading.
/// With [label], it is a bigger button with words, for example "Read to me".
class ReadAloudButton extends StatefulWidget {
  final Object id;
  final List<String> parts;
  final String? label;

  const ReadAloudButton({
    super.key,
    required this.id,
    required this.parts,
    this.label,
  });

  @override
  State<ReadAloudButton> createState() => _ReadAloudButtonState();
}

class _ReadAloudButtonState extends State<ReadAloudButton> {
  final _reader = ReadAloud.instance;

  @override
  void dispose() {
    // Leaving the page stops its reading.
    _reader.stopIfReading(widget.id);
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_reader.isReading(widget.id)) {
      await _reader.stop();
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (!await _reader.speak(widget.id, widget.parts)) {
      messenger?.showSnackBar(
        const SnackBar(
          content: Text(
            'Read aloud is not working on this phone. Check the volume or text-to-speech settings.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ReadAloudPosition?>(
      valueListenable: _reader.position,
      builder: (context, position, _) {
        final reading = position?.id == widget.id;
        final icon = Icon(
          reading ? Icons.stop_circle_outlined : Icons.volume_up_rounded,
        );
        final label = widget.label;
        if (label == null) {
          return IconButton(
            tooltip: reading ? 'Stop reading' : 'Read aloud',
            iconSize: 28,
            color: Constants.ink,
            style: IconButton.styleFrom(
              backgroundColor: reading ? Constants.sky : Constants.surfaceAlt,
            ),
            icon: icon,
            onPressed: _toggle,
          );
        }
        return OutlinedButton.icon(
          onPressed: _toggle,
          icon: icon,
          label: Text(reading ? 'Stop' : label),
          style: OutlinedButton.styleFrom(
            foregroundColor: Constants.ink,
            backgroundColor: reading ? Constants.sky : Constants.surface,
            minimumSize: const Size(0, 52),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            side: const BorderSide(color: Constants.outline),
            textStyle: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
          ),
        );
      },
    );
  }
}

/// Text that highlights each word while it is read aloud. [part] is this
/// text's index in the read-aloud list, and [skip] is the number of spoken
/// characters before it (for example "A. " before an answer).
class ReadAloudText extends StatelessWidget {
  final Object id;
  final int part;
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int skip;

  const ReadAloudText(
    this.text, {
    super.key,
    required this.id,
    required this.part,
    this.style,
    this.textAlign,
    this.skip = 0,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ReadAloudPosition?>(
      valueListenable: ReadAloud.instance.position,
      builder: (context, position, _) {
        var start = -1, end = -1;
        if (position != null && position.id == id && position.part == part) {
          // Offsets count the trimmed text that was spoken.
          final lead = text.length - text.trimLeft().length;
          start = (position.start - skip + lead).clamp(0, text.length);
          end = (position.end - skip + lead).clamp(0, text.length);
        }
        if (start >= end) {
          return Text(text, style: style, textAlign: textAlign);
        }
        return Text.rich(
          TextSpan(
            style: style,
            children: [
              TextSpan(text: text.substring(0, start)),
              TextSpan(
                text: text.substring(start, end),
                style: const TextStyle(
                  backgroundColor: Color(0xFFF6DFA4),
                  decoration: TextDecoration.underline,
                  decorationThickness: 2,
                ),
              ),
              TextSpan(text: text.substring(end)),
            ],
          ),
          textAlign: textAlign,
        );
      },
    );
  }
}
