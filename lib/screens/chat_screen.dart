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
import 'chat_media.dart';
import 'member_sheet.dart';

/// The family's own chat.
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

  final _text = TextEditingController();
  final _focus = FocusNode();
  FamilyMessage? _replyTo;
  bool _loadingOlder = false;
  bool _recording = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send(FamilyStore store, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    unawaited(store.sendMessage(trimmed, replyTo: _replyTo?.id));
    _text.clear();
    setState(() => _replyTo = null);
  }

  void _sendLocation(FamilyStore store) {
    final position = store.myPosition;
    if (position == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(S.of(context).noMyLocation)),
      );
      return;
    }
    unawaited(store.sendMessage('', position: position));
  }

  /// A photo, or where I am.
  Future<void> _attach(FamilyStore store) async {
    final s = S.of(context);
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 16, 12, 10),
          child: Column(
            children: [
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
                  onTap: () => Navigator.pop(context, value as Object),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    if (picked is! ImageSource) {
      _sendLocation(store);
      return;
    }
    final photo = await pickChatPhoto(context, picked);
    if (photo == null || !mounted) return;
    unawaited(
      store.sendMedia(MediaKind.photo, photo, replyTo: _replyTo?.id),
    );
    setState(() => _replyTo = null);
  }

  void _recorded(FamilyStore store, Uint8List? bytes, int seconds) {
    setState(() => _recording = false);
    if (bytes == null) return;
    unawaited(
      store.sendMedia(
        MediaKind.voice,
        bytes,
        seconds: seconds,
        replyTo: _replyTo?.id,
      ),
    );
    setState(() => _replyTo = null);
  }

  Future<void> _older(FamilyStore store) async {
    setState(() => _loadingOlder = true);
    await runOrExplain(context, store.repository.loadOlderMessages);
    if (mounted) setState(() => _loadingOlder = false);
  }

  Future<void> _actions(FamilyStore store, FamilyMessage message) async {
    if (message.isDeleted) return;
    final s = S.of(context);
    unawaited(HapticFeedback.selectionClick());
    final mine = store.reactions
        .where(
          (r) => r.messageId == message.id && r.memberId == store.me?.id,
        )
        .firstOrNull
        ?.emoji;
    final canDelete = message.isMine || (store.me?.isAdmin ?? false);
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
    final chat = store.chat;
    final outgoing = store.outgoing.reversed.toList();
    final count = outgoing.length + chat.length + 1;
    // With the keyboard up on a phone's side, the messages come first.
    return LayoutBuilder(
      builder: (context, box) => Column(
      children: [
        if (box.maxHeight > 250)
        BrandHeader(
          title: store.family?.name ?? s.chat,
          subtitle: s.chatNote,
          trailing: _Faces(store: store),
        ),
        Expanded(
          child: FlockPattern(
            color: context.palette.chatBird,
            scale: 0.8,
            child: chat.isEmpty && outgoing.isEmpty
                ? EmptyFlight(text: s.chatEmpty)
                : ListView.builder(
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
  Widget _top(FamilyStore store, S s, TextTheme text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: store.chat.length >= 100 && store.chat.length % 100 == 0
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
        if (message.kind == MessageKind.system)
          _Chip(text: '${s.system(message)} · ${clock(message.at)}')
        else
          _Bubble(
            store: store,
            message: message,
            showAuthor: !message.isMine && !sameAuthor,
            isNewest: i == 0,
            onLongPress: () => _actions(store, message),
            onShowOnMap: () => widget.onShowOnMap(message),
          ),
      ],
    );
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
                      '${s.answeringTo(replyTo.memberName)}: '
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
            else if (showIdeas)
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
                          side: BorderSide.none,
                          onPressed: () => _send(store, idea),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            if (_recording)
              RecordBar(
                onDone: (bytes, seconds) => _recorded(store, bytes, seconds),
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
                      hintText: s.writeHere,
                      isDense: true,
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
                      icon: Icon(
                        empty ? Icons.mic_rounded : Icons.send_rounded,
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

/// The first few people, overlapping, in the header.
class _Faces extends StatelessWidget {
  const _Faces({required this.store});

  static const _shown = 4;

  final FamilyStore store;

  @override
  Widget build(BuildContext context) {
    final members = store.members.take(_shown).toList();
    return SizedBox(
      width: 34.0 + (members.length - 1).clamp(0, _shown) * 22,
      height: 34,
      child: Stack(
        children: [
          for (final (i, m) in members.indexed)
            PositionedDirectional(
              start: i * 22,
              child: CircleAvatar(
                radius: 17,
                backgroundColor: Colors.white,
                child: MemberAvatar(
                  member: m,
                  color: lookColor(m.color, i),
                  radius: 15,
                ),
              ),
            ),
        ],
      ),
    );
  }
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
        ? SirbnaColors.danger
        : mine
            ? SirbnaColors.tealDark
            : palette.card;
    final ink = mine || sos ? Colors.white : palette.ink;
    final author = store.memberById(message.memberId);
    final index =
        author == null ? 0 : store.members.indexWhere((m) => m.id == author.id);
    final color = lookColor(author?.color, index);
    final original = store.messageById(message.replyTo);
    final reactions = <String, int>{};
    for (final r in store.reactions) {
      if (r.messageId == message.id) {
        reactions[r.emoji] = (reactions[r.emoji] ?? 0) + 1;
      }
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
                  '${original.isMine ? s.me : original.memberName}: '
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
          Icons.sos_rounded,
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
