import 'dart:async';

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
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
          child: Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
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
                  leading: Icon(icon, color: context.palette.accent),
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
    final photo = await pickChatPhoto(context, picked);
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
                            Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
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
        BrandHeader(
          title: other?.name ?? store.family?.name ?? s.chat,
          subtitle: other == null ? s.chatNote : s.privateNote(other.name),
          trailing: other == null
              ? const _CallsButton()
              : IconButton(
                  tooltip: s.callHere,
                  color: Colors.white,
                  icon: const Icon(Icons.headset_mic_rounded),
                  onPressed: () =>
                      unawaited(CallScope.read(context).call(other.id)),
                ),
        ),
        if (box.maxHeight > 250 && store.members.length > 1)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: _Chats(store: store),
          ),
        Expanded(
          child: FlockPattern(
            color: context.palette.chatBird,
            scale: 0.8,
            child: chat.isEmpty && outgoing.isEmpty
                ? EmptyFlight(
                    text: other == null
                        ? s.chatEmpty
                        : s.privateEmpty(other.name),
                  )
                : ListView.builder(
                    key: ValueKey(_with),
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                    itemCount: count,
                    itemBuilder: (context, i) {
                      if (i < outgoing.length) {
                        return _Outgoing(message: outgoing[i], store: store);
                      }
                      final at = i - outgoing.length;
                      if (at == chat.length) return _top(store, s, text);
                      return _line(store, s, chat, at);
                    },
                  ),
          ),
        ),
        _composer(store, s, showIdeas: box.maxHeight > 250),
      ],
      ),
    );
  }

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
          _arrive(store, message, i == 0, _Bubble(
            store: store,
            message: message,
            showAuthor: !message.isMine && !sameAuthor,
            isNewest: i == 0,
            onLongPress: () => _actions(store, message),
            onShowOnMap: () => widget.onShowOnMap(message),
          )),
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
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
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
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: s.attach,
                  color: palette.accent,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                  onPressed: () => _attach(store),
                ),
                Expanded(
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(_maxLength),
                    ],
                    decoration: InputDecoration(
                      hintText: switch (store.memberById(_with)) {
                        final other? => s.privateTo(other.name),
                        null => s.writeHere,
                      },
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 14,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Nothing written yet: the button records instead.
                ValueListenableBuilder(
                  valueListenable: _text,
                  builder: (context, value, _) {
                    final empty = value.text.trim().isEmpty;
                    return IconButton.filled(
                      tooltip: empty ? s.recordVoice : s.send,
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(48),
                      ),
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        transitionBuilder: (child, move) =>
                            ScaleTransition(scale: move, child: child),
                        child: Icon(
                          empty ? Icons.mic_rounded : Icons.send_rounded,
                          key: ValueKey(empty),
                        ),
                      ),
                      onPressed: () => empty
                          ? setState(() => _recording = true)
                          : _send(store, _text.text),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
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
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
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
                    isPicked ? SirbnaColors.tealDark : context.palette.soft,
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
                                    ? Colors.white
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
          borderRadius: BorderRadius.circular(14),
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

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.store,
    required this.message,
    required this.showAuthor,
    required this.isNewest,
    required this.onLongPress,
    required this.onShowOnMap,
  });

  final FamilyStore store;
  final FamilyMessage message;
  final bool showAuthor;
  final bool isNewest;
  final VoidCallback onLongPress;
  final VoidCallback onShowOnMap;

  /// Who has read my newest message.
  String? _seen(S s) {
    if (!message.isMine || !isNewest) return null;
    if (message.withId != null) return message.isSeen ? s.seen : null;
    final seen = store.seenBy(message);
    if (seen.isEmpty) return null;
    if (seen.length == store.members.length - 1 && seen.length > 1) {
      return s.seenByAll;
    }
    return s.seenBy(seen.map((m) => m.name).join(s.en ? ', ' : '، '));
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
    final original = store.messageById(message.replyTo);
    final reactions = <String, int>{};
    for (final emoji in store.reactionsTo(message).values) {
      reactions[emoji] = (reactions[emoji] ?? 0) + 1;
    }
    final seen = _seen(s);
    final bubble = GestureDetector(
      onLongPress: onLongPress,
      onDoubleTap: onLongPress,
      onTap: message.position != null && !message.isDeleted
          ? onShowOnMap
          : null,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 7),
        decoration: BoxDecoration(
          color: fill,
          boxShadow: mine || sos ? null : palette.lift,
          borderRadius: BorderRadiusDirectional.only(
            topStart: Radius.circular(mine ? 20 : (showAuthor ? 6 : 20)),
            topEnd: const Radius.circular(20),
            bottomStart: const Radius.circular(20),
            bottomEnd: Radius.circular(mine ? 6 : 20),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showAuthor)
              Text(
                author?.name ?? message.memberName,
                style: text.bodySmall?.copyWith(
                  color: sos ? Colors.white : palette.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (original != null)
              Container(
                margin: const EdgeInsets.only(bottom: 5),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: ink.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${original.isMine ? s.me : store.authorOf(original)}: '
                  '${_preview(s, original)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: ink),
                ),
              ),
            _content(s, text, ink),
            Text(
              clock(message.at),
              style: text.bodySmall?.copyWith(
                color: ink.withValues(alpha: 0.75),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(top: showAuthor ? 8 : 2, bottom: 2),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine)
            SizedBox(
              width: 38,
              child: showAuthor && author != null
                  ? GestureDetector(
                      onTap: () => showMemberSheet(context, author.id),
                      child: MemberAvatar(
                        member: author,
                        color: color,
                        radius: 16,
                      ),
                    )
                  : null,
            ),
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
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
                    Text(seen, style: text.bodySmall?.copyWith(fontSize: 11)),
                ],
              ),
            ),
          ),
          if (mine) const SizedBox(width: 2) else const SizedBox(width: 38),
        ],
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
    if (icon == null) return Text(label, style: style);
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
      alignment: AlignmentDirectional.centerEnd,
      child: GestureDetector(
        onTap: message.failed ? () => store.resend(message) : null,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 7),
          decoration: BoxDecoration(
            color: SirbnaColors.tealDark
                .withValues(alpha: message.failed ? 1 : 0.7),
            borderRadius: BorderRadius.circular(20),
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
                  Text(
                    message.failed ? s.notSent : s.sending,
                    style: text.bodySmall?.copyWith(color: Colors.white),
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
      color: Colors.white,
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
