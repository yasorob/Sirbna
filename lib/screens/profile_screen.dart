import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../brand/flock_pattern.dart';
import '../brand/looks.dart';
import '../l10n/strings.dart';
import '../theme.dart';
import '../widgets/look_picker.dart';
import '../widgets/member_pin.dart';
import '../widgets/run_or_explain.dart';

/// My name, color, icon and phone number, with the pin they make.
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
  String? _phoneError;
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
      () => repository.updateProfile(
        name: name,
        color: _color,
        avatar: _avatar,
        phone: phone.isEmpty ? null : phone,
      ),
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
    return Scaffold(
      appBar: AppBar(title: Text(s.profile)),
      body: Column(
        children: [
          ColoredBox(
            color: context.palette.header,
            child: FlockPattern(
              child: SizedBox(
                width: double.infinity,
                height: 176,
                child: Center(
                  child: MemberPin(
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
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              children: [
                Text(s.profileNote, style: text.bodySmall),
                const SizedBox(height: 14),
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
                title(s.icon),
                IconPicker(
                  icons: avatarIcons,
                  picked: _avatar,
                  letters: _initials,
                  color: lookColors[_color % lookColors.length],
                  onPick: (icon) => setState(() => _avatar = icon),
                ),
                const SizedBox(height: 22),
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
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(s.save),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
