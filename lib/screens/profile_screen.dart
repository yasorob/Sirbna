import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../brand/flock_pattern.dart';
import '../brand/looks.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/layout.dart';
import '../widgets/look_picker.dart';
import '../widgets/member_pin.dart';
import '../widgets/photo_picker.dart';
import '../widgets/run_or_explain.dart';

/// My name, photo, color, icon and phone number, with the pin they make.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final _me = StoreScope.read(context).me;
  late final _name = TextEditingController(text: _me?.name);
  late final _phone = TextEditingController(text: _me?.phone);
  late int _color;
  late String? _avatar = _me?.avatar;
  late Uint8List? _photo = _me?.photo;
  bool _newPhoto = false;
  String? _phoneError;

  /// Keeps the fields as they are when the phone is turned.
  final _fields = GlobalKey();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final members = StoreScope.read(context).members;
    final index = members.indexWhere((m) => m.isMe);
    _color = _me?.color ?? (index < 0 ? 0 : index % lookColors.length);
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  String get _initials {
    final name = _name.text.trim();
    return name.length <= 2 ? name : name.substring(0, 2);
  }

  /// Digits only, also when they were typed as Arabic numerals.
  static String _digits(String text) {
    final western = text.replaceAllMapped(
      RegExp('[٠-٩]'),
      (m) => '${m[0]!.codeUnitAt(0) - 0x0660}',
    );
    final plus = western.trimLeft().startsWith('+') ? '+' : '';
    return plus + western.replaceAll(RegExp('[^0-9]'), '');
  }

  Future<void> _pickPhoto() async {
    final photo = await pickPhoto(context);
    if (photo == null || !mounted) return;
    setState(() {
      _photo = photo;
      _newPhoto = true;
    });
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final phone = _digits(_phone.text);
    if (name.isEmpty) return;
    if (phone.isNotEmpty && !RegExp(r'^\+?[0-9]{6,15}$').hasMatch(phone)) {
      setState(() => _phoneError = S.of(context).badPhone);
      return;
    }
    final repository = StoreScope.read(context).repository;
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    final saved = await runOrExplain(
      context,
      () async {
        await repository.updateProfile(
          name: name,
          color: _color,
          avatar: _avatar,
          phone: phone.isEmpty ? null : phone,
        );
        if (_newPhoto) await repository.setPhoto(_photo);
      },
    );
    if (saved) {
      navigator.pop();
    } else if (mounted) {
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final text = Theme.of(context).textTheme;
    Widget title(String label) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 10),
          child: Text(label, style: text.titleMedium),
        );
    final photo = _photo;
    final preview = ColoredBox(
      color: context.palette.header,
      child: FlockPattern(
        child: Center(
          child: MemberPin(
            photo: photo,
            mark: PersonMark(
              avatar: _avatar,
              initials: _initials,
              size: 20,
            ),
            label: _name.text.trim(),
            color: lookColors[_color % lookColors.length],
          ),
        ),
      ),
    );
    final fields = Column(
      key: _fields,
      children: [
        Expanded(
          child: Narrow(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              children: [
                Text(s.profileNote, style: text.bodySmall),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _saving ? null : _pickPhoto,
                  icon: Icon(
                    Icons.photo_camera_rounded,
                    color: context.palette.accent,
                  ),
                  label: Text(photo == null ? s.addPhoto : s.changePhoto),
                ),
                if (photo != null)
                  TextButton(
                    onPressed: () => setState(() {
                      _photo = null;
                      _newPhoto = true;
                    }),
                    child: Text(s.removePhoto),
                  ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  inputFormatters: [LengthLimitingTextInputFormatter(40)],
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: s.yourName),
                ),
                title(s.color),
                ColorPicker(
                  picked: _color,
                  onPick: (i) => setState(() => _color = i),
                ),
                if (photo == null) ...[
                  title(s.icon),
                  IconPicker(
                    icons: avatarIcons,
                    picked: _avatar,
                    letters: _initials,
                    color: lookColors[_color % lookColors.length],
                    onPick: (icon) => setState(() => _avatar = icon),
                  ),
                ],
                const SizedBox(height: 24),
                TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [LengthLimitingTextInputFormatter(20)],
                  onChanged: (_) => setState(() => _phoneError = null),
                  decoration: InputDecoration(
                    labelText: s.phone,
                    helperText: s.phoneNote,
                    helperMaxLines: 3,
                    errorText: _phoneError,
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Narrow(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(s.save),
              ),
            ),
          ),
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: Text(s.profile)),
      body: isWide(context)
          ? Row(
              children: [
                Expanded(flex: 2, child: preview),
                Expanded(flex: 3, child: fields),
              ],
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: SizedBox(
                      height: 172,
                      width: double.infinity,
                      child: preview,
                    ),
                  ),
                ),
                Expanded(child: fields),
              ],
            ),
    );
  }
}
