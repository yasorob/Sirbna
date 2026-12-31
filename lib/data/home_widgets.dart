export 'home_widgets_none.dart' if (dart.library.io) 'home_widgets_io.dart';

/// The widgets a phone's home screen can have.
enum HomeWidgetKind { family, fine, call, chat, ask, sos, bar }

/// One line of the chat widget.
typedef WidgetLine = ({String name, String text, DateTime at});

/// One line of the family widget.
class WidgetPerson {
  const WidgetPerson({
    required this.id,
    required this.name,
    required this.letters,
    required this.color,
    required this.line,
    this.battery,
    this.isMe = false,
  });

  final String id;
  final String name;
  final String letters;
  final int color;

  /// Where the person is, and since when that is known.
  final String line;
  final int? battery;
  final bool isMe;

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'letters': letters,
        'color': color,
        'line': line,
        if (isMe) 'me': true,
        if (battery != null) 'battery': battery,
      };
}
