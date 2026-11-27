import 'package:app_smarana/features/notes/widgets/note_drawing_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round trips drawing strokes through encode and decode', () {
    final strokes = [
      NoteDrawingStroke(
        points: const [Offset(0.1, 0.2), Offset(0.5, 0.75)],
        color: 0xFF112233,
        width: 4,
      ),
      NoteDrawingStroke(
        points: const [Offset(0.9, 0.9)],
        color: 0xFF000000,
        width: 12,
        erase: true,
      ),
    ];

    final decoded = decodeNoteDrawing(encodeNoteDrawing(strokes));

    expect(decoded, hasLength(2));
    expect(decoded[0].points, strokes[0].points);
    expect(decoded[0].color, 0xFF112233);
    expect(decoded[0].width, 4);
    expect(decoded[0].erase, isFalse);
    expect(decoded[1].points, strokes[1].points);
    expect(decoded[1].erase, isTrue);
  });

  test('returns no strokes for invalid or unexpected drawing data', () {
    expect(decodeNoteDrawing(null), isEmpty);
    expect(decodeNoteDrawing('not json'), isEmpty);
    expect(decodeNoteDrawing('{"strokes":"nope"}'), isEmpty);
  });
}
