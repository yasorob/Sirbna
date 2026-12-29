import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/brand_header.dart';

const _topics = [
  (
    Icons.question_answer_rounded,
    'زر «وينكم؟»',
    'بدل ما تتصل على كل واحد، تضغطه مرة. يطلع السؤال عند العيلة كلها، '
        'ويختارون رد جاهز بضغطة: بالبيت، بالدوام، بالطريق، أو كل شي تمام. '
        'ردودهم تظهر لك جنب أسمائهم.',
  ),
  (
    Icons.sos,
    'زر النجدة',
    'تضغطه ثلاث ثواني، فيوصل العيلة تنبيه أحمر ومعه مكانك. لما تصير بخير، '
        'ارجع للزر واضغط «أنا بخير»، فيختفي عند الكل. واللي يسكّر التنبيه على '
        'جواله ما يرجع يطلع له. بعد ساعة ينتهي لحاله.',
  ),
  (
    Icons.gps_fixed_rounded,
    'دقة المكان',
    'الـGPS يخطي عادةً كم متر، وأكثر داخل البيوت. عشان كذا، اللي بينهم أقل '
        'من 40 متر نجمعهم على دبوس واحد. لأدق نتيجة، اسمح بـ«الموقع الدقيق» '
        'وخلّ الواي فاي شغّال.',
  ),
  (
    Icons.notifications_active_rounded,
    'التنبيهات',
    'توصل الحين للي التطبيق شغّال عنده، ولو بالخلفية. لو سكّره، ما يوصله '
        'شي لين يفتحه. لا تعتمدوا عليها في الطوارئ.',
  ),
];

/// Explains the parts that aren't obvious.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(
        children: [
          const BrandHeader(title: 'كيف يشتغل سربنا؟', canGoBack: true),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
              children: [
                for (final (icon, title, body) in _topics)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: SirbnaColors.breeze,
                          foregroundColor: SirbnaColors.tealDark,
                          child: Icon(icon),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title, style: text.titleMedium),
                              Text(body, style: text.bodyLarge),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
