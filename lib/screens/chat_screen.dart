import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart' show ImageSource;

import '../app.dart';
import '../brand/flight.dart';
import '../brand/flock_pattern.dart';
import '../brand/looks.dart';
import '../data/family_store.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/brand_header.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';
import '../widgets/motion.dart';
import 'calls_screen.dart';
import 'chat_media.dart';
import 'member_sheet.dart';

/// The family's own chat, and the private ones between two people.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.onShowOnMap});

  final ValueChanged<FamilyMessage> onShowOnMap;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  static const _maxLength = 1000;
  static const _emojis = ['❤️', '👍', '😂', '🤲', '🌹', '😮'];
  static const _ideas = ['#arrived', '#road', '#call', '#fine'];

  /// One for each chat, so that what was meant for one person never ends up in
  /// front of everyone.
  final _drafts = <String?, TextEditingController>{};
  late final FamilyStore _store = StoreScope.read(context);
  String? _with;
  final _focus = FocusNode();
  final _scroll = ScrollController();

  /// Scrolled up, away from the newest message.
  bool _isUp = false;
  FamilyMessage? _replyTo;
  bool _loadingOlder = false;
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    _with = _store.chatWith;
    _store.addListener(_onStore);
  }

  /// Another chat was opened: an answer or a recording begun in the last one
  /// doesn't come along.
  void _onStore() {
    if (_store.chatWith == _with) return;
    _focus.unfocus();
    setState(() {
      _with = _store.chatWith;
      _replyTo = null;
      _recording = false;
    });
  }

  TextEditingController get _text =>
      _drafts.putIfAbsent(_with, TextEditingController.new);

  @override
  void dispose() {
    _store.removeListener(_onStore);
    for (final draft in _drafts.values) {
      draft.dispose();
    }
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(FamilyStore store, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    unawaited(store.sendMessage(trimmed, replyTo: _replyTo?.id, toId: _with));
    _text.clear();
    setState(() => _replyTo = null);
  }

  void _sendLocation(FamilyStore store, String? toId) {
    final position = store.myPosition;
    if (position == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).noMyLocation)),
      );
      return;
    }
    unawaited(store.sendMessage('', position: position, toId: toId));
  }

  /// A photo, or where I am.
  Future<void> _attach(FamilyStore store) async {
    final s = S.of(context);
    // Else the keyboard comes back by itself once this is closed.
    _focus.unfocus();
    // Whoever it was for when it was begun.
    final toId = _with;
    final replyTo = _replyTo?.id;
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 24, bottom: 20),
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  children: [
                    for (final idea in _ideas)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ActionChip(
                          label: Text(s.quick(idea)),
                          backgroundColor: context.palette.soft,
                          onPressed: () => Navigator.pop(context, idea),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              for (final (value, icon, label) in [
                // A phone's browser offers its camera by itself.
                if (!kIsWeb)
                  (ImageSource.camera, Icons.photo_camera_rounded, s.takePhoto),
                (ImageSource.gallery, Icons.photo_library_rounded, s.fromGallery),
                ('here', Icons.add_location_alt_rounded, s.shareLocation),
              ])
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Icon(icon),
                  title: Text(label),
                  onTap: () => Navigator.pop(context, value),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked is String && picked != 'here') {
      _send(store, picked);
      return;
    }
    if (picked is! ImageSource) {
      _sendLocation(store, toId);
      return;
    }
    await _sendPhoto(store, picked, replyTo: replyTo, toId: toId);
  }

  Future<void> _sendPhoto(
    FamilyStore store,
    ImageSource source, {
    required int? replyTo,
    required String? toId,
  }) async {
    final photo = await pickChatPhoto(context, source);
    if (photo == null || !mounted) return;
    unawaited(
      store.sendMedia(MediaKind.photo, photo, replyTo: replyTo, toId: toId),
    );
    setState(() => _replyTo = null);
  }

  void _recorded(
    FamilyStore store,
    Uint8List? bytes,
    int seconds,
    String? toId,
  ) {
    setState(() => _recording = false);
    if (bytes == null) return;
    unawaited(
      store.sendMedia(
        MediaKind.voice,
        bytes,
        seconds: seconds,
        replyTo: _replyTo?.id,
        toId: toId,
      ),
    );
    setState(() => _replyTo = null);
  }

  Future<void> _older(FamilyStore store) async {
    setState(() => _loadingOlder = true);
    await runOrExplain(
      context,
      _with == null
          ? store.repository.loadOlderMessages
          : store.repository.loadOlderDirect,
    );
    if (mounted) setState(() => _loadingOlder = false);
  }

  Future<void> _actions(FamilyStore store, FamilyMessage message) async {
    if (message.isDeleted) return;
    final s = S.of(context);
    unawaited(HapticFeedback.selectionClick());
    _focus.unfocus();
    final mine = store.reactionsTo(message)[store.me?.id];
    final canDelete = message.isMine ||
        (message.withId == null && store.can(Right.messages));
    final choice = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final emoji in _emojis)
                    InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.pop(context, emoji),
                      child: CircleAvatar(
                        radius: 24,
                        backgroundColor: emoji == mine
                            ? context.palette.soft
                            : context.palette.card,
                        child:
                            Text(emoji, style: const TextStyle(fontSize: 20)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              for (final (key, icon, label) in [
                ('reply', Icons.reply_rounded, s.answer),
                if (message.kind == MessageKind.text && message.media == null)
                  ('copy', Icons.copy_rounded, s.copy),
                if (canDelete)
                  ('delete', Icons.delete_outline_rounded, s.delete),
              ])
                ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  onTap: () => Navigator.pop(context, key),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'reply':
        setState(() => _replyTo = message);
        _focus.requestFocus();
      case 'copy':
        await Clipboard.setData(
          ClipboardData(text: s.quick(message.text ?? '')),
        );
      case 'delete':
        await runOrExplain(
          context,
          () => store.repository.deleteMessage(message.id),
        );
      default:
        await runOrExplain(
          context,
          () => store.repository
              .react(message.id, choice == mine ? null : choice),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    final other = store.memberById(_with);
    final chat = store.linesWith(_with);
    final outgoing = store.outgoingTo(_with).reversed.toList();
    final count = outgoing.length + chat.length + 1;
    // With the keyboard up on a phone's side, the messages come first.
    return LayoutBuilder(
      builder: (context, box) => Column(
      children: [
        if (box.maxHeight > 250)
        GestureDetector(
          excludeFromSemantics: true,
          onTap: other == null
              ? null
              : () => showMemberSheet(context, other.id),
          child: BrandHeader(
          title: other?.name ?? store.family?.name ?? s.chat,
          subtitle: other == null ? s.chatNote : s.privateNote(other.name),
          trailing: other == null
              ? const _CallsButton()
              : IconButton(
                  tooltip: s.callHere,
                  color: context.palette.ink,
                  icon: const Icon(Icons.headset_mic_rounded),
                  onPressed: () =>
                      unawaited(CallScope.read(context).call(other.id)),
                ),
        ),
        ),
        if (box.maxHeight > 250 && store.members.length > 1)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Chats(store: store),
          ),
        Expanded(
          child: FlockPattern(
            // The flock is for a page with nothing on it yet.
            color: chat.isEmpty && outgoing.isEmpty
                ? context.palette.chatBird
                : context.palette.page,
            scale: 0.8,
            child: chat.isEmpty && outgoing.isEmpty
                ? EmptyFlight(
                    text: other == null
                        ? s.chatEmpty
                        : s.privateEmpty(other.name),
                  )
                : _withWayDown(s, ListView.builder(
                    key: ValueKey(_with),
                    controller: _scroll,
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: count,
                    itemBuilder: (context, i) {
                      if (i < outgoing.length) {
                        return _Outgoing(message: outgoing[i], store: store);
                      }
                      final at = i - outgoing.length;
                      if (at == chat.length) return _top(store, s, text);
                      return _line(store, s, chat, at);
                    },
                  )),
          ),
        ),
        _composer(store, s, showIdeas: box.maxHeight > 250),
      ],
      ),
    );
  }

  /// A way back to the newest message, once they are far from it.
  Widget _withWayDown(S s, Widget list) => NotificationListener<ScrollNotification>(
        onNotification: (scroll) {
          final up = scroll.metrics.pixels > 500;
          if (scroll.metrics.axis == Axis.vertical && up != _isUp) {
            setState(() => _isUp = up);
          }
          return false;
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            list,
            Positioned(
              right: 12,
              bottom: 12,
              child: AnimatedScale(
                scale: _isUp ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IconButton(
                  tooltip: s.toNewest,
                  style: IconButton.styleFrom(
                    backgroundColor: context.palette.raised,
                    foregroundColor: context.palette.accent,
                    elevation: 2,
                    shadowColor: const Color(0x6612304A),
                    fixedSize: const Size.square(44),
                  ),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  onPressed: () {
                    if (!_scroll.hasClients) return;
                    unawaited(
                      _scroll.animateTo(
                        0,
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      );

  /// Above the oldest line.
  Widget _top(FamilyStore store, S s, TextTheme text) {
    // All private chats are read together, a page at a time.
    final read = (_with == null ? store.chat : store.direct).length;
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: read >= 100 && read % 100 == 0
            ? Center(
                child: TextButton(
                  onPressed: _loadingOlder ? null : () => _older(store),
                  child: Text(s.olderMessages),
                ),
              )
            : Text(
                s.chatKept,
                textAlign: TextAlign.center,
                style: text.bodySmall,
              ),
      );
  }

  Widget _line(FamilyStore store, S s, List<FamilyMessage> chat, int i) {
    final message = chat[i];
    final older = i + 1 < chat.length ? chat[i + 1] : null;
    final newDay = older == null ||
        s.day(older.at, store.now) != s.day(message.at, store.now);
    final sameAuthor = !newDay &&
        older.memberId == message.memberId &&
        older.kind != MessageKind.system;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (newDay) _Chip(text: s.day(message.at, store.now)),
        if (message.kind == MessageKind.system) ...[
          // Nothing for news that this version doesn't know yet.
          if (s.system(message) case final line when line.isNotEmpty)
            _Chip(text: '$line · ${clock(message.at)}'),
        ] else
          _arrive(store, message, i == 0, _SwipeToAnswer(
            id: message.id,
            onAnswer: message.isDeleted
                ? null
                : () {
                    setState(() => _replyTo = message);
                    _focus.requestFocus();
                  },
            child: _Bubble(
            store: store,
            message: message,
            isFirst: !sameAuthor,
            isNewest: i == 0,
            onLongPress: () => _actions(store, message),
            onShowOnMap: () => widget.onShowOnMap(message),
          ))),
      ],
    );
  }

  /// Only a line that came just now moves in. The rest are simply there.
  Widget _arrive(
    FamilyStore store,
    FamilyMessage message,
    bool isNewest,
    Widget bubble,
  ) {
    if (isNewest && store.now.difference(message.at).inSeconds.abs() < 6) {
      _arrived.add(message.id);
    }
    return _arrived.contains(message.id)
        ? Appear(
            key: ValueKey(message.id),
            from: const Offset(0, 22),
            child: bubble,
          )
        : bubble;
  }

  final _arrived = <int>{};

  /// Ready answers are offered when there is something to answer. They are
  /// always behind the plus.
  bool _isMyTurn(FamilyStore store) {
    final last = store.linesWith(_with).firstOrNull;
    return last == null || !last.isMine;
  }

  Widget _composer(FamilyStore store, S s, {required bool showIdeas}) {
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final replyTo = _replyTo;
    return Material(
      color: palette.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (replyTo != null)
              Row(
                children: [
                  Icon(Icons.reply_rounded, size: 20, color: palette.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${s.answeringTo(store.authorOf(replyTo))}: '
                      '${_preview(s, replyTo)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.bodySmall,
                    ),
                  ),
                  IconButton(
                    tooltip: s.cancel,
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => setState(() => _replyTo = null),
                  ),
                ],
              )
            else if (showIdeas && _isMyTurn(store))
              SizedBox(
                height: 42,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final idea in _ideas)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ActionChip(
                          label: Text(s.quick(idea)),
                          backgroundColor: palette.soft,
                          onPressed: () => _send(store, idea),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            if (_recording)
              RecordBar(
                key: ValueKey(_with),
                onDone: (bytes, seconds) =>
                    _recorded(store, bytes, seconds, _with),
              )
            else
            // As in the chat apps people know: the field with what can be
            // added inside its end, and next to it the one round button.
            ValueListenableBuilder(
              valueListenable: _text,
              builder: (context, value, _) {
                final empty = value.text.trim().isEmpty;
                return Row(
                  // The round button is on the right in every language, on the
                  // side of the messages it sends.
                  textDirection: TextDirection.ltr,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.card,
                          borderRadius: BorderRadius.circular(_barHeight / 2),
                        ),
                        child: Row(
                          textDirection: TextDirection.ltr,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: _barHeight,
                                ),
                                child: Align(
                                  heightFactor: 1,
                                  child: _field(store, s),
                                ),
                              ),
                            ),
                            _BarIcon(
                              tooltip: s.attach,
                              // Upright it is taller than the camera next to
                              // it, and seems to hang lower.
                              icon: Transform.rotate(
                                angle: math.pi / 4,
                                child: const Icon(
                                  Icons.attach_file_rounded,
                                  size: 24,
                                ),
                              ),
                              onPressed: () => _attach(store),
                            ),
                            // A phone's browser offers its camera by itself.
                            if (empty && !kIsWeb)
                              _BarIcon(
                                tooltip: s.takePhoto,
                                icon: const Icon(
                                  Icons.photo_camera_outlined,
                                  size: 24,
                                ),
                                onPressed: () => _sendPhoto(
                                  store,
                                  ImageSource.camera,
                                  replyTo: _replyTo?.id,
                                  toId: _with,
                                ),
                              ),
                            const SizedBox(width: 8),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Nothing written yet: the button records instead.
                    IconButton.filled(
                      tooltip: empty ? s.recordVoice : s.send,
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(_barHeight),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, move) =>
                            ScaleTransition(scale: move, child: child),
                        child: Icon(
                          empty ? Icons.mic_rounded : Icons.send_rounded,
                          key: ValueKey(empty),
                          textDirection: TextDirection.ltr,
                        ),
                      ),
                      onPressed: () => empty
                          ? setState(() => _recording = true)
                          : _send(store, _text.text),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(FamilyStore store, S s) => TextField(
        controller: _text,
        focusNode: _focus,
        minLines: 1,
        maxLines: 5,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(_maxLength)],
        decoration: InputDecoration(
          hintText: switch (store.memberById(_with)) {
            final other? => s.privateTo(other.name),
            null => s.writeHere,
          },
          hintMaxLines: 1,
          isCollapsed: true,
          filled: false,
          border: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.fromLTRB(18, 12, 8, 12),
        ),
      );
}

String _preview(S s, FamilyMessage m) {
  if (m.isDeleted) return s.deletedMessage;
  return switch (m.kind) {
    MessageKind.location =>
      (m.text ?? '').isEmpty ? s.theirLocation : m.text!,
    MessageKind.ask => s.askedLine,
    MessageKind.sos => s.sosLine,
    _ => s.mediaWord(m) ?? s.quick(m.text ?? ''),
  };
}

/// Picks whose chat is open: the whole family's, or one with a single person.
class _Chats extends StatelessWidget {
  const _Chats({required this.store});

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        children: [
          _Pick(
            label: s.familyChat,
            isPicked: store.chatWith == null,
            unread: store.chatWith == null ? 0 : store.unread,
            onTap: () => store.chatWith = null,
            leading: CircleAvatar(
              radius: 15,
              backgroundColor: context.palette.surface,
              child: Icon(
                Icons.groups_rounded,
                size: 20,
                color: context.palette.accent,
              ),
            ),
          ),
          for (final (i, m) in store.members.indexed)
            if (!m.isMe)
              _Pick(
                label: m.name,
                isPicked: store.chatWith == m.id,
                unread: store.unreadFrom(m.id),
                onTap: () => store.chatWith = m.id,
                leading: MemberAvatar(
                  member: m,
                  color: lookColor(m.color, i),
                  radius: 15,
                ),
              ),
        ],
      ),
    );
  }
}

class _Pick extends StatelessWidget {
  const _Pick({
    required this.label,
    required this.isPicked,
    required this.unread,
    required this.onTap,
    required this.leading,
  });

  final String label;
  final bool isPicked;
  final int unread;
  final VoidCallback onTap;
  final Widget leading;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Semantics(
          button: true,
          selected: isPicked,
          child: Badge.count(
            count: unread,
            isLabelVisible: unread > 0,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                color:
                    isPicked ? context.palette.picked : context.palette.soft,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Material(
              type: MaterialType.transparency,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(8, 7, 16, 7),
                  child: Row(
                    children: [
                      leading,
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 130),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: isPicked
                                    ? context.palette.onPicked
                                    : context.palette.ink,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        ),
      );
}

/// A day, or a line the server wrote.
class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: context.palette.soft,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: context.palette.ink),
        ),
      ),
    );
  }
}

/// The height of the field and of the button next to it.
const _barHeight = 52.0;

/// Something to add, inside the end of the field.
class _BarIcon extends StatelessWidget {
  const _BarIcon({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final Widget icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 42,
        height: _barHeight,
        child: IconButton(
          tooltip: tooltip,
          padding: EdgeInsets.zero,
          color: context.palette.muted,
          icon: icon,
          onPressed: onPressed,
        ),
      );
}

/// The direction of the first letter, whatever the app's language is.
TextDirection? _directionOf(String words) {
  final letter = RegExp(r'[A-Za-z\u00C0-\u024F\u0590-\u08FF\uFB1D-\uFEFC]')
      .firstMatch(words)?[0];
  if (letter == null) return null;
  return letter.codeUnitAt(0) < 0x0590 ? TextDirection.ltr : TextDirection.rtl;
}

/// The corners of a bubble: the one it speaks from is sharper.
///
/// Mine are on the right and the others' on the left, in Arabic too, as people
/// are used to. Only what is inside a bubble follows the language.
BorderRadius _corners({required bool mine, required bool isFirst}) =>
    BorderRadius.only(
      topLeft: Radius.circular(!mine && isFirst ? 5 : 18),
      topRight: Radius.circular(mine && isFirst ? 5 : 18),
      bottomLeft: const Radius.circular(16),
      bottomRight: const Radius.circular(16),
    );

/// Pulling a message to the side answers it.
class _SwipeToAnswer extends StatelessWidget {
  const _SwipeToAnswer({
    required this.id,
    required this.onAnswer,
    required this.child,
  });

  final int id;
  final VoidCallback? onAnswer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (onAnswer == null) return child;
    final around = Directionality.of(context);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Dismissible(
        key: ValueKey('answer $id'),
        direction: DismissDirection.startToEnd,
        dismissThresholds: const {DismissDirection.startToEnd: 0.2},
        confirmDismiss: (_) async {
          unawaited(HapticFeedback.selectionClick());
          onAnswer!();
          return false;
        },
        background: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.reply_rounded, color: context.palette.accent),
          ),
        ),
        child: Directionality(textDirection: around, child: child),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.store,
    required this.message,
    required this.isFirst,
    required this.isNewest,
    required this.onLongPress,
    required this.onShowOnMap,
  });

  final FamilyStore store;
  final FamilyMessage message;

  /// The first of some lines by the same person.
  final bool isFirst;
  final bool isNewest;
  final VoidCallback onLongPress;
  final VoidCallback onShowOnMap;

  /// Who has read my newest message to everyone, while not all of them have.
  /// The marks next to the time say the rest.
  String? _seen(S s) {
    if (!message.isMine || !isNewest || message.withId != null) return null;
    final seen = store.seenBy(message);
    if (seen.isEmpty || seen.length == store.members.length - 1) return null;
    return s.seenBy(seen.map((m) => m.name).join(s.en ? ', ' : '، '));
  }

  /// 0: sent, 1: seen by some, 2: seen by all.
  int get _marks {
    if (message.withId != null) return message.isSeen ? 2 : 0;
    final seen = store.seenBy(message).length;
    return seen == 0
        ? 0
        : seen >= store.members.length - 1
            ? 2
            : 1;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final palette = context.palette;
    final text = Theme.of(context).textTheme;
    final mine = message.isMine;
    final sos = message.kind == MessageKind.sos;
    final fill = sos
        ? SirbnaColors.fazaa
        : mine
            ? SirbnaColors.tealDark
            : palette.raised;
    final ink = mine || sos ? Colors.white : palette.ink;
    final author = store.memberById(message.memberId);
    final index =
        author == null ? 0 : store.members.indexWhere((m) => m.id == author.id);
    final color = lookColor(author?.color, index);
    // Between two people it is always clear who speaks.
    final named = !mine && message.withId == null;
    final original = store.messageById(message.replyTo);
    final reactions = <String, int>{};
    for (final emoji in store.reactionsTo(message).values) {
      reactions[emoji] = (reactions[emoji] ?? 0) + 1;
    }
    final seen = _seen(s);
    final timeStyle = text.bodySmall?.copyWith(
      color: ink.withValues(alpha: 0.75),
      fontSize: 12,
      height: 1.3,
    );
    final time = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(clock(message.at), style: timeStyle),
        if (mine && !message.isDeleted) ...[
          const SizedBox(width: 4),
          Icon(
            _marks == 0 ? Icons.done_rounded : Icons.done_all_rounded,
            size: 15,
            color: _marks == 2
                ? const Color(0xFF8FF0E4)
                : Colors.white.withValues(alpha: 0.7),
            semanticLabel: _marks == 0 ? s.sentOnly : s.seen,
          ),
        ],
      ],
    );
    final isPhoto = message.media == MediaKind.photo && !message.isDeleted;
    final side = isPhoto ? 6.0 : 12.0;
    final bubble = LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onLongPress: onLongPress,
        onDoubleTap: onLongPress,
        onTap: message.position != null && !message.isDeleted
            ? onShowOnMap
            : null,
        child: Container(
          padding: EdgeInsets.fromLTRB(side, 7, side, 6),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: _corners(mine: mine, isFirst: isFirst),
          ),
          child: Stack(
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (named && isFirst)
                    Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isPhoto ? 6 : 0,
                      ),
                      child: Text(
                        author?.name ?? message.memberName,
                        style: text.bodySmall?.copyWith(
                          color: sos ? Colors.white : palette.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (original != null)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: ink.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${original.isMine ? s.me : store.authorOf(original)}: '
                        '${_preview(s, original)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall?.copyWith(color: ink),
                      ),
                    ),
                  _room(
                    context,
                    _content(s, text, ink),
                    timeStyle,
                    box.maxWidth - side * 2,
                  ),
                ],
              ),
              PositionedDirectional(
                end: isPhoto ? 4 : 0,
                bottom: 0,
                child: time,
              ),
            ],
          ),
        ),
      ),
    );
    final beside = SizedBox(
      width: 40,
      child: isFirst && author != null
          ? Align(
              alignment: Alignment.topLeft,
              child: GestureDetector(
                onTap: () => showMemberSheet(context, author.id),
                child: MemberAvatar(member: author, color: color, radius: 16),
              ),
            )
          : null,
    );
    return Padding(
      padding: EdgeInsets.only(top: isFirst ? 8 : 2),
      child: Row(
        textDirection: TextDirection.ltr,
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mine) const SizedBox(width: 56) else if (named) beside,
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                textDirection: TextDirection.ltr,
                crossAxisAlignment:
                    mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  bubble,
                  if (reactions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Wrap(
                        spacing: 4,
                        children: [
                          for (final MapEntry(:key, :value)
                              in reactions.entries)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: palette.soft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(value > 1 ? '$key $value' : key),
                            ),
                        ],
                      ),
                    ),
                  if (seen != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        seen,
                        style: text.bodySmall?.copyWith(fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!mine) const SizedBox(width: 56),
        ],
      ),
    );
  }

  /// Leaves room for the time: after the last word when it fits there, else on
  /// a line of its own.
  Widget _room(
    BuildContext context,
    Widget content,
    TextStyle? timeStyle,
    double width,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    final around = Directionality.of(context);
    double wide(TextPainter painter) {
      painter.layout(maxWidth: width);
      return painter.width;
    }

    final time = TextPainter(
      text: TextSpan(text: clock(message.at), style: timeStyle),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    );
    final needed = wide(time) + (message.isMine ? 19 : 0);
    final below = time.height + 2;
    time.dispose();
    if (content is Text && !message.isDeleted) {
      final direction = content.textDirection ?? around;
      final words = TextPainter(
        text: TextSpan(
          text: content.data,
          style: DefaultTextStyle.of(context).style.merge(content.style),
        ),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final last = words.computeLineMetrics().lastOrNull?.width ?? 0;
      words.dispose();
      if (direction == around && last + needed + 12 <= width) {
        return ConstrainedBox(
          constraints: BoxConstraints(minWidth: last + needed + 12),
          child: content,
        );
      }
    }
    return Padding(
      padding: EdgeInsets.only(bottom: below),
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: needed),
        child: content,
      ),
    );
  }

  Widget _content(S s, TextTheme text, Color ink) {
    final style = text.bodyLarge?.copyWith(color: ink);
    if (message.isDeleted) {
      return Text(
        s.deletedMessage,
        style: style?.copyWith(fontStyle: FontStyle.italic),
      );
    }
    switch (message.media) {
      case MediaKind.photo:
        return PhotoContent(store: store, id: message.id, ink: ink);
      case MediaKind.voice:
        return VoiceContent(
          store: store,
          id: message.id,
          seconds: message.seconds ?? 0,
          ink: ink,
        );
      case null:
    }
    final (icon, label) = switch (message.kind) {
      MessageKind.location => (
          Icons.place_rounded,
          (message.text ?? '').isEmpty ? s.openOnMap : message.text!,
        ),
      MessageKind.ask => (Icons.question_answer_rounded, s.askedLine),
      MessageKind.sos => (
          Icons.campaign_rounded,
          message.isOver ? s.sosLineOver : s.sosLine,
        ),
      _ => (null, s.quick(message.text ?? '')),
    };
    if (icon == null) {
      return Text(label, style: style, textDirection: _directionOf(label));
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: ink, size: 22),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: style?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// My message on its way, or stuck.
class _Outgoing extends StatelessWidget {
  const _Outgoing({required this.message, required this.store});

  final OutgoingMessage message;
  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    return Align(
      alignment: Alignment.centerRight,
      child: GestureDetector(
        onTap: message.failed ? () => store.resend(message) : null,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.only(top: 6, left: 56),
          padding: const EdgeInsets.fromLTRB(12, 7, 12, 6),
          decoration: BoxDecoration(
            color: SirbnaColors.tealDark
                .withValues(alpha: message.failed ? 1 : 0.7),
            borderRadius: _corners(mine: true, isFirst: true),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (message.media == MediaKind.photo && message.bytes != null)
                PhotoThumb(bytes: message.bytes!)
              else
              Text(
                message.media == MediaKind.voice
                    ? s.voiceNote
                    : message.position == null
                    ? s.quick(message.text)
                    : s.theirLocation,
                style: text.bodyLarge?.copyWith(color: Colors.white),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      message.failed ? s.notSent : s.sending,
                      style: text.bodySmall?.copyWith(color: Colors.white),
                    ),
                  ),
                  if (message.failed)
                    IconButton(
                      tooltip: s.delete,
                      visualDensity: VisualDensity.compact,
                      color: Colors.white,
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => store.discard(message),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Opens the list of calls, and counts the missed ones that weren't seen.
class _CallsButton extends StatelessWidget {
  const _CallsButton();

  @override
  Widget build(BuildContext context) {
    final missed =
        CallScope.of(context).missedSince(AppScope.of(context).callsSeen);
    return IconButton(
      tooltip: S.of(context).callLog,
      color: context.palette.ink,
      // A screen reader says what the button is, not the number on it.
      icon: ExcludeSemantics(
        child: Badge.count(
          count: missed,
          isLabelVisible: missed > 0,
          child: const Icon(Icons.phone_callback_rounded),
        ),
      ),
      onPressed: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const CallsScreen()),
      ),
    );
  }
}
