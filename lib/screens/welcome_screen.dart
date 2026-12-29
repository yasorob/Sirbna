import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../brand/flock_pattern.dart';
import '../brand/sirbna_logo.dart';
import '../data/family_repository.dart';
import '../theme.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _myName = TextEditingController();
  final _family = TextEditingController();
  final _code = TextEditingController();
  bool _joining = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _myName.dispose();
    _family.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_busy) return;
    final store = StoreScope.read(context);
    final myName = _myName.text.trim();
    final other = (_joining ? _code : _family).text.trim();
    if (myName.isEmpty || other.isEmpty) {
      setState(
        () => _error = _joining ? 'اكتب اسمك والرمز' : 'اكتب اسمك واسم العيلة',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await (_joining
          ? store.joinFamily(other, myName)
          : store.createFamily(other, myName));
    } on FamilyException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SirbnaColors.teal,
      body: FlockPattern(
        gold: true,
        scale: 0.8,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 40),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const _Hello(),
                    _form(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _form() {
    return Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('عيلة جديدة'),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('عندي رمز'),
                            ),
                          ],
                          selected: {_joining},
                          onSelectionChanged: (choice) => setState(() {
                            _joining = choice.first;
                            _error = null;
                          }),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _myName,
                          textInputAction: TextInputAction.next,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(40),
                          ],
                          decoration: const InputDecoration(
                            labelText: 'اسمك، مثل ما تعرفك العيلة',
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          key: ValueKey(_joining),
                          controller: _joining ? _code : _family,
                          textInputAction: TextInputAction.done,
                          textDirection: _joining ? TextDirection.ltr : null,
                          autocorrect: !_joining,
                          inputFormatters: [
                            LengthLimitingTextInputFormatter(40),
                          ],
                          onSubmitted: (_) => _go(),
                          decoration: InputDecoration(
                            labelText: _joining ? 'رمز الدعوة' : 'اسم العيلة',
                          ),
                        ),
                        if (_error case final error?)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                              error,
                              style: const TextStyle(
                                color: SirbnaColors.danger,
                              ),
                            ),
                          ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _busy ? null : _go,
                          child: Text(
                            _busy
                                ? 'لحظة...'
                                : _joining
                                    ? 'انضم للسرب'
                                    : 'ابدأ السرب',
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'كل واحد يشارك مكانه برضاه، ويوقّف المشاركة متى ما يبي.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: SirbnaColors.slate,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  );
  }
}

/// The logo on a plain teal disc, so that no bird crosses it.
class _Hello extends StatelessWidget {
  const _Hello();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 24),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 34),
      decoration: BoxDecoration(
        color: SirbnaColors.teal,
        borderRadius: BorderRadius.circular(36),
      ),
      child: const Column(
        children: [
          SirbnaLogo(
            width: 240,
            pinColor: Colors.white,
            wordColor: Colors.white,
          ),
          SizedBox(height: 26),
          Text(
            'كلٌّ في دربه، وسربنا واحد',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
