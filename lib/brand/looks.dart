import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme.dart';
import 'bird.dart';

/// The colors and icons that people and places can pick from. They are chosen
/// to sit well next to the brand's teal and navy, with white on top. Gold is
/// missing on purpose: it is kept for arrivals.
///
/// The server stores positions and keys, so never reorder or rename these.
const lookColors = [
  SirbnaColors.teal,
  SirbnaColors.navy,
  Color(0xFF7A3E8E), // plum
  Color(0xFFB4462F), // clay
  Color(0xFF2F62B5), // blue
  Color(0xFFB83B6E), // rose
  Color(0xFF277A4C), // palm
  Color(0xFF8A5A2B), // date
  Color(0xFF1B7396), // sea
  Color(0xFF4B4FA8), // dusk
  Color(0xFF5E7A2E), // olive
  SirbnaColors.slate,
];

Color lookColor(int? picked, int index) =>
    lookColors[(picked ?? index) % lookColors.length];

const birdAvatar = 'bird';

/// For people. The brand's bird comes first, and is drawn, not an icon.
const avatarIcons = <String, IconData>{
  birdAvatar: Icons.circle,
  'star': Icons.star_rounded,
  'heart': Icons.favorite_rounded,
  'sun': Icons.wb_sunny_rounded,
  'moon': Icons.nightlight_round,
  'flower': Icons.local_florist_rounded,
  'coffee': Icons.coffee_rounded,
  'ball': Icons.sports_soccer_rounded,
  'game': Icons.sports_esports_rounded,
  'car': Icons.directions_car_rounded,
  'book': Icons.menu_book_rounded,
  'music': Icons.music_note_rounded,
  'paw': Icons.pets_rounded,
  'palette': Icons.palette_rounded,
  'plane': Icons.flight_rounded,
  'cake': Icons.cake_rounded,
  'bolt': Icons.bolt_rounded,
};

/// For places.
const placeIcons = <String, IconData>{
  'home': Icons.home_rounded,
  'grandma': Icons.cottage_rounded,
  'school': Icons.school_rounded,
  'work': Icons.work_rounded,
  'mosque': Icons.mosque_rounded,
  'hospital': Icons.local_hospital_rounded,
  'gym': Icons.fitness_center_rounded,
  'club': Icons.sports_soccer_rounded,
  'shop': Icons.shopping_bag_rounded,
  'market': Icons.local_grocery_store_rounded,
  'food': Icons.restaurant_rounded,
  'coffee': Icons.coffee_rounded,
  'park': Icons.park_rounded,
  'beach': Icons.beach_access_rounded,
  'farm': Icons.agriculture_rounded,
  'airport': Icons.flight_rounded,
  'parking': Icons.local_parking_rounded,
  'star': Icons.star_rounded,
  'pin': Icons.place_rounded,
};

IconData placeIcon(Place place) =>
    placeIcons[place.icon] ?? placeIcons[guessPlaceIcon(place.name)]!;

/// A fitting icon from the words in a place's name, until someone picks one.
String guessPlaceIcon(String name) {
  final text = name.toLowerCase();
  const words = {
    'grandma': ['جدتي', 'جدي', 'الجدة', 'grand'],
    'home': ['بيت', 'منزل', 'دار', 'home', 'house'],
    'school': ['مدرس', 'جامعة', 'روضة', 'كلية', 'school', 'college', 'uni'],
    'work': ['دوام', 'شغل', 'عمل', 'مكتب', 'work', 'office'],
    'mosque': ['مسجد', 'جامع', 'mosque'],
    'gym': ['جيم', 'gym'],
    'club': ['نادي', 'ملعب', 'club'],
    'hospital': ['مستشف', 'عياد', 'hospital', 'clinic'],
    'market': ['سوبر', 'بقال', 'market'],
    'shop': ['سوق', 'مول', 'mall', 'shop'],
    'food': ['مطعم', 'restaurant'],
    'coffee': ['كافيه', 'قهوة', 'cafe', 'coffee'],
    'park': ['حديقة', 'park'],
    'beach': ['بحر', 'شاطئ', 'beach'],
    'farm': ['مزرعة', 'استراحة', 'farm'],
    'airport': ['مطار', 'airport'],
  };
  for (final MapEntry(:key, :value) in words.entries) {
    if (value.any(text.contains)) return key;
  }
  return 'pin';
}

/// What stands for a person inside a pin or a circle: the picked icon, the
/// brand's bird, or the first letters of the name.
class PersonMark extends StatelessWidget {
  const PersonMark({
    super.key,
    required this.avatar,
    required this.initials,
    required this.size,
    this.color = Colors.white,
  });

  final String? avatar;
  final String initials;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (avatar == birdAvatar) {
      return SizedBox(
        height: size * 1.5,
        child: Center(child: Bird(width: size * 1.45, color: color)),
      );
    }
    final icon = avatarIcons[avatar];
    if (icon != null) return Icon(icon, size: size * 1.45, color: color);
    return Text(
      initials,
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w700,
        height: 1.5,
      ),
    );
  }
}
