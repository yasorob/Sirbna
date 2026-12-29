import 'package:flutter/material.dart';

import '../app.dart';
import '../brand/sirbna_logo.dart';
import '../theme.dart';

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _name = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _create() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'اكتبوا اسم للعيلة');
      return;
    }
    StoreScope.read(context).createFamily(name);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SirbnaColors.teal,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight - 48),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 56),
                    child: Column(
                      children: [
                        SirbnaLogo(
                          width: 260,
                          pinColor: Colors.white,
                          wordColor: Colors.white,
                        ),
                        SizedBox(height: 28),
                        Text(
                          'كلٌّ في دربه، وسربنا واحد',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _name,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _create(),
                          decoration: InputDecoration(
                            labelText: 'اسم العيلة',
                            errorText: _error,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _create,
                          child: const Text('ابدأ السرب'),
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
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
