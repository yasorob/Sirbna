import 'package:flutter/widgets.dart';

import '../brand/looks.dart' show IconGroup;
import '../data/alert_sounds.dart';
import '../data/family_repository.dart';
import '../data/home_widgets.dart' show HomeWidgetKind;
import '../data/models.dart';
import '../data/place_search.dart';

/// Every word the app shows, in both languages, side by side.
///
/// The Arabic is one dialect throughout: everyday Saudi. New lines should be
/// too. Nothing assumes whether the reader is a man or a woman where a
/// neutral wording exists.
class S {
  const S(this.en);

  factory S.of(BuildContext context) =>
      S(Localizations.localeOf(context).languageCode == 'en');

  final bool en;

  String _(String ar, String english) => en ? english : ar;

  // Common --------------------------------------------------------------------

  String get appName => _('سربنا', 'Sirbna');
  String get tagline =>
      _('كلٌّ في دربه، وسربنا واحد', 'Many paths, one flock');
  String get ok => _('تمام', 'OK');
  String get cancel => _('إلغاء', 'Cancel');
  String get save => _('حفظ', 'Save');
  String get delete => _('حذف', 'Delete');
  String get close => _('سكّر', 'Close');
  String get next => _('التالي', 'Next');
  String get skip => _('تخطّي', 'Skip');
  String get copy => _('نسخ', 'Copy');
  String get copied => _('تم النسخ', 'Copied');
  String get retry => _('حاول مرة ثانية', 'Try again');
  String get me => _('أنا', 'Me');
  String mine(String name) => _('$name (أنا)', '$name (me)');
  String get noConnection =>
      _('ما قدرنا نوصل للسيرفر. تأكد من النت.', "Can't reach the server. Check your connection.");

  String error(FamilyError error) => switch (error) {
        FamilyError.offline => _(
            'ما فيه اتصال. تأكد من النت وحاول مرة ثانية.',
            'No connection. Check your internet and try again.',
          ),
        FamilyError.badCode => _(
            'الرمز غلط أو انتهى. اطلب رمز جديد.',
            'That code is wrong or has expired. Ask for a new one.',
          ),
        FamilyError.familyFull => _(
            'العائلة وصلت 20 شخص، وهذا الحد الأقصى.',
            'The family has 20 people, which is the most it can have.',
          ),
        FamilyError.nameTaken => _(
            'فيه شخص بنفس الاسم في العائلة. إذا هو أنت، لا تنضم من جديد: اطلب منهم رمز رجوع واختر «أرجع لعائلتي». وإذا لا، زيد على اسمك شي يفرّقكم.',
            "Someone in this family already has that name. If it's you, don't join again: ask them for a return code and choose “I'm coming back”. If not, add something to your name to tell you apart.",
          ),
        FamilyError.lastAdmin => _(
            'لازم يبقى مشرف واحد على الأقل. خلّ واحد ثاني مشرف أول.',
            'The family needs at least one admin. Make someone else an admin first.',
          ),
        FamilyError.tooSoon => _(
            'بشويش، انتظر ثواني وحاول.',
            'Slow down a little and try again in a few seconds.',
          ),
        FamilyError.adminOnly => _(
            'هذي للمشرف بس.',
            'Only an admin can do this.',
          ),
        FamilyError.notAllowed => _(
            'هذي مو من صلاحياتك. اطلبها من المشرف.',
            "You're not allowed to do this. Ask an admin.",
          ),
        FamilyError.busy => _(
            'في مكالمة ثانية الحين.',
            'On another call right now.',
          ),
        FamilyError.callOver => _('المكالمة انتهت.', 'That call is over.'),
        FamilyError.paused => _(
            'مشاركتك متوقفة. رجّعها أول عشان يشوفون طريقك.',
            'Your sharing is paused. Resume it first, so they can follow.',
          ),
        FamilyError.alreadyThere =>
          _('أنت هناك الحين.', "You're already there."),
        FamilyError.meetupOver =>
          _('اللقاء هذا انتهى.', 'That meeting is over.'),
        FamilyError.badTime => _(
            'اختر وقت جاي، خلال أسبوع.',
            'Pick a time that is still to come, within a week.',
          ),
        FamilyError.tooMany => _(
            'وصلتوا 30 تنبيه تأخير، وهذا الحد الأقصى.',
            'The family has 30 late alerts, which is the most it can have.',
          ),
        FamilyError.notYours => _(
            'هذي لصاحبها أو للمشرف بس.',
            'Only whoever made it, or an admin, can do this.',
          ),
        FamilyError.notShared => _(
            'طريق اليوم مو مشغّل عنده.',
            'They have not turned on their day route.',
          ),
        FamilyError.tooBig => _(
            'الملف كبير. جرّب أصغر.',
            'That is too large to send. Try a smaller one.',
          ),
        FamilyError.other => _(
            'صار خطأ. حاول مرة ثانية.',
            'Something went wrong. Try again.',
          ),
      };

  // Time and distance ---------------------------------------------------------

  String get now => _('الحين', 'now');

  String ago(DateTime at, DateTime from) {
    final minutes = from.difference(at).inMinutes;
    if (minutes < 1) return now;
    if (minutes < 60) return _('قبل $minutes د', '$minutes min ago');
    if (minutes < 24 * 60) {
      return _('قبل ${minutes ~/ 60} س', '${minutes ~/ 60} h ago');
    }
    final days = minutes ~/ (24 * 60);
    return _('قبل $days يوم', '$days d ago');
  }

  /// Below 40 meters GPS can't tell, so it says so.
  String distance(double meters) {
    if (meters < 40) return _('جنبك', 'Next to you');
    if (meters < 1000) {
      final rounded = (meters / 10).round() * 10;
      return _('على بعد $rounded م', '$rounded m away');
    }
    final km = meters / 1000;
    final text = km < 10 ? km.toStringAsFixed(1) : '${km.round()}';
    return _('على بعد $text كم', '$text km away');
  }

  String day(DateTime at, DateTime from) {
    DateTime date(DateTime t) => DateTime(t.year, t.month, t.day);
    // Rounded, because a day can be 23 or 25 hours long.
    final days = (date(from).difference(date(at)).inHours / 24).round();
    if (days <= 0) return _('اليوم', 'Today');
    if (days == 1) return _('أمس', 'Yesterday');
    return '${at.day}/${at.month}/${at.year}';
  }

  // First steps ---------------------------------------------------------------

  List<(String, String)> get intro => [
        (
          _('عائلتك على خريطة وحدة', 'Your family on one map'),
          _(
            'شوف وين كل واحد الحين، واعرف أول ما يوصل البيت أو المدرسة.',
            'See where everyone is, and know the moment they reach home or school.',
          ),
        ),
        (
          _('سؤال واحد يكفي', 'One question is enough'),
          _(
            '«وينكم؟» توصل للكل، ويردّون بضغطة. ومعها محادثة ومكالمات للعائلة بس.',
            '“Where are you?” reaches everyone, and they answer with one tap. Chat and calls too, for family only.',
          ),
        ),
        (
          _('برضاك أنت', 'Only if you want to'),
          _(
            'مكانك لعائلتك بس. ما نبيع بياناتك، ولا فيه إعلانات. مجاني للكل.',
            'Only your family sees where you are. No ads, and your data is never sold. Free for everyone.',
          ),
        ),
      ];
  String get start => _('نبدأ', "Let's start");
  String get newFamily => _('عائلة جديدة', 'New family');
  String get haveInvite => _('معي دعوة', 'I was invited');
  String get comingBack => _('أرجع لعائلتي', "I'm coming back");
  String get yourName =>
      _('اسمك، مثل ما تعرفك العائلة', 'Your name, as your family knows you');
  String get familyName => _('اسم العائلة', "Your family's name");
  String get inviteCode => _('رمز الدعوة', 'Invite code');
  String get returnCode => _('رمز الرجوع', 'Return code');
  String get startFlock => _('ابدأ السرب', 'Start the flock');
  String get joinFlock => _('انضم للسرب', 'Join the flock');
  String get returnToFlock => _('ارجع للسرب', 'Return to the flock');
  String get oneMoment => _('لحظة...', 'One moment...');
  String get needNames =>
      _('اكتب اسمك واسم العائلة', "Enter your name and the family's name");
  String get needInvite => _('اكتب اسمك والرمز', 'Enter your name and the code');
  String get needReturn => _('اكتب رمز الرجوع', 'Enter your return code');
  String get consentNote => _(
        'كل واحد يشارك مكانه برضاه. وإذا ما تبي تشارك، طفّ الموقع من الجوال.',
        "Everyone shares by choice. If you don't want to share, turn off location on your phone.",
      );
  String get returnNote => _(
        'حذفت التطبيق أو غيّرت جوالك؟ رمز الرجوع يرجّعك بنفس اسمك وسجلك. ضاع الرمز؟ أي أحد من عائلتك يطلّعه لك: يضغط على اسمك، ثم «رمز رجوع».',
        "Deleted the app or changed phones? Your return code brings back your name and history. Lost it? Anyone in your family can make one: they tap your name, then “Return code”.",
      );
  String get movedAway => _(
        'ما عدت في العائلة على هذا الجوال. يا إنك رجعت من جوال ثاني، أو المشرف أخرجك.',
        'This phone is no longer in the family. Either you came back on another phone, or an admin removed you.',
      );

  // Tabs ----------------------------------------------------------------------

  String get map => _('الخريطة', 'Map');
  String get chat => _('المحادثة', 'Chat');
  String get places => _('الأماكن', 'Places');
  String get history => _('السجل', 'History');
  String get account => _('حسابي', 'Me');

  String get copyLink => _('انسخ الرابط', 'Copy link');
  String get linkCopied => _('انسخ الرابط. الصقه وين ما تبي.', 'Link copied. Paste it anywhere.');
  String get more => _('المزيد', 'More');
  String get message => _('رسالة', 'Message');
  String get callShort => _('مكالمة', 'Call');
  String get moreTitle => _('وش تبي تسوي؟', 'What would you like to do?');
  String get moreOptions => _('خيارات أكثر', 'More options');
  String get showDetails => _('اعرض التفاصيل', 'Show details');
  String get hideDetails => _('اخفِ التفاصيل', 'Hide details');
  String get alertsPage => _('التنبيهات والأصوات', 'Alerts and sounds');
  String get alertsPageNote =>
      _('اختر وش يوصلك، وكيف.', 'Choose what reaches you, and how.');
  String get lookPage => _('المظهر واللغة', 'Look and language');
  String get iconAndColor => _('الرمز واللون', 'Icon and color');
  String get noLocationShort => _('بدون موقع', 'Unknown');
  String get pausedShort => _('متوقفة', 'Paused');

  // Map -----------------------------------------------------------------------

  String get visible => _('مكانك ظاهر للعائلة', 'Your family can see you');
  String get paused => _('مشاركتك متوقفة', 'Sharing is paused');
  String get searching => _('ندوّر على مكانك...', 'Finding you...');
  String get stale => _(
        'ما فيه اتصال. الأماكن ممكن تكون قديمة',
        'No connection. Locations may be old',
      );
  String get allowLocation => _(
        'مكانك ما يظهر. اضغط للسماح بالموقع',
        "You're hidden. Tap to allow location",
      );
  String get locationBlocked => _(
        'اسمح بالموقع من إعدادات الجوال',
        "Allow location in your phone's settings",
      );
  String get locationOff =>
      _('شغّل خدمة الموقع في الجوال', "Turn on your phone's location");
  String get sosRunning =>
      _('فزعتك شغّالة. اضغط لإلغائها', 'Your SOS is on. Tap to cancel');
  String get showEveryone => _('اعرض العائلة كلها', 'Show the whole family');
  String get showMe => _('مكاني', 'My location');
  String get expandMap => _('كبّر الخريطة', 'Full-screen map');
  String get shrinkMap => _('صغّر الخريطة', 'Exit full screen');
  String get searchMap => _('ابحث عن مكان أو شخص', 'Search places or people');
  String get searchSpot => _('ابحث عن مكان', 'Search for a place');
  String get searchHere => _('ابحث هنا', 'Search this area');
  String get clear => _('امسح', 'Clear');
  String get aroundHere => _('قريب من هنا', 'Around here');
  String get nearMe => _('قريب منك', 'Near you');
  String nearWhom(String name) => _('قريب من $name', 'Near $name');
  String get recent => _('بحثت عنها قبل شوي', 'Recent');
  String get nothingFound => _(
        'ما لقينا شي. جرّب اسم أقصر، أو بالإنجليزي.',
        'Nothing found. Try a shorter name, or the name in Arabic.',
      );
  String get noneNearby => _(
        'ما لقينا شي قريب. حرّك الخريطة وابحث مرة ثانية.',
        'Nothing close by. Move the map and search again.',
      );
  String get searchFailed => _(
        'البحث ما يشتغل الحين. تأكد من النت وجرّب بعد شوي.',
        "Search isn't answering. Check your internet and try again shortly.",
      );
  String get tryAgain => _('جرّب مرة ثانية', 'Try again');
  String get thisSpot => _('هذا المكان', 'This spot');
  String get sendToFamily => _('أرسله للعائلة', 'Send to family');
  String get sentToFamily => _('وصل محادثة العائلة', 'Sent to the family chat');
  String get saveAsPlace => _('احفظه', 'Save');
  String get whatAddress => _('وش العنوان؟', 'What’s the address?');
  String get noAddress => _('ما له عنوان على الخريطة', 'The map has no address for it');
  String nearby(Nearby kind) => switch (kind) {
        Nearby.food => _('مطاعم', 'Food'),
        Nearby.coffee => _('كوفي', 'Coffee'),
        Nearby.pharmacy => _('صيدليات', 'Pharmacies'),
        Nearby.hospital => _('مستشفيات', 'Hospitals'),
        Nearby.fuel => _('محطات بنزين', 'Gas stations'),
        Nearby.market => _('بقالات', 'Groceries'),
        Nearby.mosque => _('مساجد', 'Mosques'),
        Nearby.mall => _('مولات', 'Malls'),
        Nearby.park => _('حدائق', 'Parks'),
        Nearby.bank => _('بنوك وصرافات', 'Banks and ATMs'),
      };
  String get inviteFamily => _('ادعُ عائلتك', 'Invite your family');
  String get inviteSomeone => _('ادعُ شخص للعائلة', 'Invite someone');
  String get aloneNote => _(
        'أنت لحالك هنا. أرسل لهم الرمز ويظهرون على خريطتك.',
        "You're alone here. Send them the code and they'll appear on your map.",
      );
  String get whereAreYou => _('وينكم؟', 'Where are you?');
  String get asking => _('نسألهم...', 'Asking...');
  String get sharingPaused => _('المشاركة متوقفة', 'Sharing is paused');
  String get noLocationYet => _('المكان ما وصل للحين', 'No location yet');
  String and(String a, String b) => _('$a و$b', '$a and $b');

  // On my way, and meeting up -------------------------------------------------

  String get onMyWay => _('أنا بالطريق', 'On my way');
  String get meetUp => _('نتقابل', 'Meet up');
  String get meetHere => _('نتقابل هنا', 'Meet here');
  String get whereTo => _('وين رايح؟', 'Where to?');
  String get whereToNote => _(
        'تشوف العائلة طريقك وكم باقي لك، ويوصلهم خبر أول ما توصل.',
        'Your family follows you there, sees about how long is left, and hears when you arrive.',
      );
  String get whereMeet => _('وين نتقابل؟', 'Where shall we meet?');
  String get searchOther => _('مكان ثاني', 'Somewhere else');
  String atPerson(String name) => _('مكان $name', '$name’s spot');
  String get whereIAm => _('مكاني الحين', 'Where I am now');
  String duration(Duration d) {
    final minutes = (d.inSeconds / 60).ceil();
    if (minutes < 60) return _('$minutes د', '$minutes min');
    final hours = minutes ~/ 60;
    final rest = minutes % 60;
    if (rest == 0) return _('$hours س', '$hours h');
    return _('$hours س و$rest د', '$hours h $rest min');
  }

  String roughly(Duration d) => _('تقريباً ${duration(d)}', 'about ${duration(d)}');
  String wayTo(String place) => _('بالطريق إلى $place', 'On the way to $place');
  String get endTrip => _('ألغِ الطريق', 'End the trip');
  String get etaNote => _(
        'الوقت تقدير من المسافة والسرعة، وما يحسب الزحمة.',
        "The time is a guess from distance and speed. It doesn't know the traffic.",
      );
  String meetAt(String place, DateTime? at, DateTime now) {
    if (at == null) return _('اللقاء: $place', 'Meeting at $place');
    final day = _sameDay(at, now) ? '' : ' ${weekday(at.weekday)}';
    return _('اللقاء: $place$day ${clock(at)}', 'Meeting at $place,$day ${clock(at)}');
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  String get when => _('متى؟', 'When?');
  String get rightNow => _('الحين', 'Now');
  String get pickTime => _('اختر وقت', 'Pick a time');
  String get tellFamily => _('بلّغ العائلة', 'Tell the family');
  String get imComing => _('جاي', "I'm coming");
  String get cantCome => _('ما أقدر', "I can't");
  String get isComing => _('جاي', 'Coming');
  String get notComing => _('ما يقدر', "Can't come");
  String get noAnswerYet => _('ما رد للحين', 'No answer yet');
  String get isThere => _('وصل', 'There');
  String comingCount(int n) => switch (n) {
        1 => _('واحد جاي', '1 coming'),
        2 => _('اثنين جايين', '2 coming'),
        _ => _('$n جايين', '$n coming'),
      };
  String get endMeet => _('ألغِ اللقاء', 'Cancel the meeting');
  String endMeetQuestion(String place) =>
      _('تلغي اللقاء في $place؟', 'Cancel the meeting at $place?');
  String get endMeetNote =>
      _('يوصل خبر للعائلة كلها.', 'The whole family is told.');

  // "Didn't arrive" -----------------------------------------------------------

  String get checks => _('إذا ما وصل أحد', "If someone doesn't arrive");
  String get checksNote => _(
        'اختر الشخص والمكان والوقت. إذا جا الوقت وما وصل، يوصلكم تنبيه.',
        "Pick a person, a place and a time. If they aren't there by then, you all get an alert.",
      );
  String get checksEmpty => _(
        'مثلاً: إذا سارة ما وصلت المدرسة قبل 7:30، بلّغونا.',
        "For example: if Sara isn't at school by 7:30, tell us.",
      );
  String get checksSeen => _(
        'العائلة كلها تشوف هذي التنبيهات، حتى الشخص نفسه.',
        'The whole family can see these alerts, including the person they are about.',
      );
  String get addCheck => _('أضف تنبيه تأخير', 'Add a late alert');
  String get who => _('مين؟', 'Who?');
  String get where => _('وين؟', 'Where?');
  String get byWhen => _('قبل أي ساعة؟', 'By what time?');
  String get whichDays => _('أي أيام؟', 'On which days?');
  String checkLine(String place, String time) =>
      _('$place قبل $time', '$place by $time');
  String get needPlaceFirst => _(
        'احفظ مكان أول، مثل المدرسة، ثم ارجع هنا.',
        'Save a place first, such as school, then come back here.',
      );
  String get checkDeleted => _('حذفنا التنبيه', 'Alert deleted');
  String weekday(int day) => switch (day) {
        1 => _('الاثنين', 'Mon'),
        2 => _('الثلاثاء', 'Tue'),
        3 => _('الأربعاء', 'Wed'),
        4 => _('الخميس', 'Thu'),
        5 => _('الجمعة', 'Fri'),
        6 => _('السبت', 'Sat'),
        _ => _('الأحد', 'Sun'),
      };
  String days(Set<int> days) {
    if (days.length == 7) return _('كل يوم', 'Every day');
    // From Sunday, as the week starts here.
    return [
      for (final d in const [7, 1, 2, 3, 4, 5, 6])
        if (days.contains(d)) weekday(d),
    ].join(en ? ', ' : '، ');
  }

  // Day route and driving -----------------------------------------------------

  String get dayRoute => _('طريق اليوم', 'Day route');
  String routeOf(String name) => _('طريق $name', "$name's route");
  String get routeOffer => _(
        'شغّله عشان تشوف العائلة طريقك خلال اليوم: وين مريت، ووين وقفت، وأعلى سرعة. أنت بس تقدر تشغّله أو توقّفه. ينحذف كل شي بعد 30 يوم، وإذا وقّفته ينحذف على طول.',
        'Turn it on to let your family see your way through the day: where you went, where you stopped, and your top speed. Only you can turn it on or off. Everything is erased after 30 days, and at once when you turn it off.',
      );
  String get routeIsOn => _('طريق اليوم شغّال', 'Your day route is on');
  String get routeIsOnNote => _(
        'من الحين تشوف عائلتك طريقك خلال اليوم: وين مريت، ووين وقفت، وأعلى سرعة. ينحذف بعد 30 يوم. تقدر توقّفه الحين، أو أي وقت من «حسابي» ثم «طريق اليوم».',
        'From now on your family sees your way through the day: where you went, where you stopped, and your top speed. It is erased after 30 days. You can stop it now, or any time under “Me”, then “Day route”.',
      );
  String get stopForMe => _('وقّفه لي', 'Stop it for me');
  String get pickDay => _('اختر يوم', 'Pick a day');
  String get dayBefore => _('اليوم اللي قبله', 'The day before');
  String get dayAfter => _('اليوم اللي بعده', 'The day after');
  String get playDay => _('حرّك الشريط وشوف وين كان', 'Slide to see where they were');
  String get byCar => _('بالسيارة', 'By car');
  String get onFoot => _('مشي', 'On foot');
  String stopsCount(int n) => _(
        switch (n) {
          1 => 'وقفة وحدة',
          2 => 'وقفتين',
          > 2 && < 11 => '$n وقفات',
          _ => '$n وقفة',
        },
        n == 1 ? '1 stop' : '$n stops',
      );
  String get leaveLocked => _(
        'الخروج من العائلة مقفول عليك. يفتحه لك المشرف.',
        "You can't leave by yourself. An admin can change that.",
      );
  String get toNewest => _('لآخر رسالة', 'To the newest message');
  String get sentOnly => _('انرسلت', 'Sent');
  String get shareRoute => _('شارك طريقي', 'Share my route');
  String get stopRouteQuestion =>
      _('توقّف طريق اليوم؟', 'Stop sharing your route?');
  String get stopRouteNote => _(
        'ينحذف طريقك المحفوظ كله، وما يرجع.',
        'The routes saved so far are erased for good.',
      );
  String get stopRoute => _('وقّفه', 'Stop it');
  String routeOffFor(String name) => _(
        'طريق اليوم موقّف عند $name. كل واحد يشغّله أو يوقّفه لنفسه من صفحته.',
        "$name's day route is off. Each person turns it on or off for themselves, on their own page.",
      );
  String get routeEmpty => _(
        'ما فيه طريق محفوظ لهذا اليوم.',
        'No route was saved for this day.',
      );
  String get routeRough => _(
        'الخط يوصل بين نقاط، فممكن يقطع بين الشوارع.',
        'The line joins separate points, so it can cut across streets.',
      );
  String get distanceWord => _('المسافة', 'Distance');
  String get drivingWord => _('بالسيارة', 'Driving');
  String get topSpeedWord => _('أعلى سرعة', 'Top speed');
  String km(double meters) => meters < 1000
      ? _('${(meters / 10).round() * 10} م', '${(meters / 10).round() * 10} m')
      : _('${(meters / 1000).toStringAsFixed(1)} كم', '${(meters / 1000).toStringAsFixed(1)} km');
  String kmh(int speed) => _('$speed كم/س', '$speed km/h');
  String get aStop => _('وقفة', 'A stop');
  String get speedAlerts => _('تنبيه السرعة', 'Speed alert');
  String get speedAlertsNote => _(
        'إذا أحد طريق اليوم شغّال عنده وتعدّى هذي السرعة، يوصلكم تنبيه. السرعة من الـGPS وتقريبية.',
        'You all get an alert when someone whose “Day route” is on goes faster than this. The speed comes from GPS, so it is approximate.',
      );
  String get noSpeedAlert => _('بدون', 'Off');

  // Photos and voice notes ----------------------------------------------------

  String get photo => _('صورة', 'Photo');
  String get voiceNote => _('رسالة صوتية', 'Voice note');
  String get recordVoice => _('سجّل رسالة صوتية', 'Record a voice note');
  String get voiceNoMic => _(
        'اسمح للتطبيق بالمايكروفون عشان تسجّل.',
        'Allow the microphone to record.',
      );
  String get recording => _('نسجّل...', 'Recording...');
  String get attach => _('أرسل صورة أو مكانك', 'Send a photo or your location');
  String get play => _('شغّل', 'Play');
  String get stop => _('وقّف', 'Stop');
  String get mediaGone => _(
        'ما عاد محفوظ. ننظّف الصور والصوت بعد 30 يوم.',
        'No longer kept. Photos and voice notes are erased after 30 days.',
      );
  String get mediaRetry => _('ما وصل. اضغط للإعادة', "Didn't load. Tap to retry");
  String get cantPlay =>
      _('ما قدرنا نشغّل الصوت على هذا الجهاز.', "Couldn't play that here.");

  /// What a photo or voice note is called where it can't be shown.
  String? mediaWord(FamilyMessage m) => switch (m.media) {
        MediaKind.photo => photo,
        MediaKind.voice => voiceNote,
        // The alerts of a closed app only get the text.
        null => switch (m.text) {
            '📷' => '📷 $photo',
            '🎤' => '🎤 $voiceNote',
            _ => null,
          },
      };

  // Asking and answering ------------------------------------------------------

  String get asked => _('سألنا العائلة: وينكم؟', 'We asked: where are you?');
  String get askedNote => _(
        'وصلهم سؤالك، ويختارون الرد بضغطة. الردود تظهر هنا أول ما توصل.',
        'They pick an answer with one tap. Answers appear here as they come in.',
      );
  String get waiting => _('ننتظر الرد...', 'Waiting...');
  String asksWhere(String name) =>
      _('سؤال من $name: وينكم؟', '$name asks: where are you?');
  String get pickAnswer => _(
        'اختر ردّك، ويوصل للعائلة على طول.',
        'Pick an answer. Your family gets it right away.',
      );
  String get answerSent => _('أرسلنا ردّك للعائلة', 'Your answer was sent');

  /// Quick replies travel as codes, so each person reads them in their own
  /// language.
  String quick(String text) => switch (text) {
        '#home' => _('بالبيت', 'At home'),
        '#work' => _('بالدوام', 'At work'),
        '#road' => _('بالطريق', 'On my way'),
        '#fine' => _('كل شي تمام', 'All good'),
        '#safe' => _('الحمد لله على السلامة', 'Glad you made it'),
        '#ok' => _(
            'أنا بخير، لغيت الفزعة',
            "I'm fine, I cancelled the SOS",
          ),
        '#arrived' => _('وصلت', 'I arrived'),
        '#call' => _('اتصل عليّ', 'Call me'),
        _ => text,
      };

  // Arrivals and history ------------------------------------------------------

  String event(FamilyEvent e) => e.type == EventType.arrived
      ? _('${e.memberName}: وصول إلى ${e.placeName}',
          '${e.memberName} arrived at ${e.placeName}')
      : _('${e.memberName}: خروج من ${e.placeName}',
          '${e.memberName} left ${e.placeName}');
  String eventShort(FamilyEvent e) => e.type == EventType.arrived
      ? _('وصول إلى ${e.placeName}', 'Arrived at ${e.placeName}')
      : _('خروج من ${e.placeName}', 'Left ${e.placeName}');
  String get historyNote =>
      _('من وصل، ومن طلع، ومتى.', 'Who arrived, who left, and when.');
  String get historyEmpty => _(
        'ما فيه شي للحين. إذا وصل أحد لمكان محفوظ أو طلع منه، يظهر هنا.',
        'Nothing yet. When someone reaches or leaves a saved place, it shows here.',
      );
  String historyKept(int days) => _(
        'نحفظ آخر $days يوم بس، وبعدها ينحذف.',
        'We keep the last $days days only, then erase them.',
      );
  String get everyone => _('الكل', 'Everyone');

  // Places --------------------------------------------------------------------

  String get placesNote => _(
        'نبلّغكم إذا وصل أحد أو طلع.',
        'We tell you when someone arrives or leaves.',
      );
  String get placesEmpty => _(
        'ابدؤوا بالبيت: أول ما يوصله أحد، يجيكم خبر.',
        "Start with home: you'll hear the moment someone gets there.",
      );
  String get addPlace => _('أضف مكان', 'Add a place');
  String get newPlace => _('مكان جديد', 'New place');
  String get editPlace => _('تعديل المكان', 'Edit place');
  String get placeName => _('اسم المكان', "The place's name");
  String get needPlaceName => _('اكتب اسم المكان', 'Give the place a name');
  String get moveMap => _(
        'حرّك الخريطة لين يصير الدبوس على المكان بالضبط.',
        'Move the map until the pin is exactly on the place.',
      );
  String radius(int m) => _('المسافة حول المكان: $m متر', 'Around it: $m m');
  String get icon => _('الرمز', 'Icon');
  String get color => _('اللون', 'Color');
  String get tellUs => _('نبلّغكم عند', 'Tell us when someone');
  String alertOn(AlertOn on) => switch (on) {
        AlertOn.both => _('الوصول والخروج', 'Arrives or leaves'),
        AlertOn.arrived => _('الوصول بس', 'Arrives'),
        AlertOn.left => _('الخروج بس', 'Leaves'),
      };
  String get noAlert => _('بدون تنبيه', 'No alerts');
  String hereNow(String names) => _('هنا الحين: $names', 'Here now: $names');
  String get savePlace => _('احفظ المكان', 'Save place');
  String deletePlace(String name) => _('تحذف «$name»؟', 'Delete “$name”?');
  String get deletePlaceNote => _(
        'تتوقف تنبيهات الوصول والخروج لهذا المكان عند العائلة كلها.',
        'Arrival and departure alerts for it stop for the whole family.',
      );
  String alertsFor(String name) => _('تنبيهات $name', 'Alerts for $name');
  List<(String, String)> get placeIdeas => [
        ('home', _('البيت', 'Home')),
        ('school', _('المدرسة', 'School')),
        ('work', _('الدوام', 'Work')),
        ('grandma', _('بيت الجدة', "Grandma's")),
        ('mosque', _('المسجد', 'Mosque')),
        ('family', _('بيت العائلة', 'Family house')),
        ('villa', _('بيت عمي', "Uncle's")),
        ('apartment', _('العمارة', 'Our building')),
      ];

  String iconGroup(IconGroup group) => switch (group) {
        IconGroup.homes => _('بيوت', 'Homes'),
        IconGroup.daily => _('كل يوم', 'Every day'),
        IconGroup.outings => _('طلعات', 'Going out'),
        IconGroup.marks => _('علامات', 'Marks'),
      };

  // From Google Maps ----------------------------------------------------------

  String get fromGoogle => _('أضف من خرائط قوقل', 'Add from Google Maps');
  String get fromGoogleHow => _(
        '1. افتح المكان في خرائط قوقل.\n2. اضغط «مشاركة»، واختر سربنا.\n3. يفتح عندك باسمه ومكانه. اختر رمزه واحفظه.',
        '1. Open the place in Google Maps.\n2. Tap “Share” and pick Sirbna.\n3. It opens here with its name and spot. Pick an icon and save it.',
      );
  String get openGoogle => _('افتح خرائط قوقل', 'Open Google Maps');
  String get searchGoogle => _('ابحث في خرائط قوقل', 'Search in Google Maps');
  String get thenShare => _(
        'إذا لقيته، اضغط «مشاركة» واختر سربنا.',
        'Once you find it, tap “Share” and pick Sirbna.',
      );
  String get openingLink => _('نفتح الموقع...', 'Opening the place...');
  String get fromLink => _('المكان من الرابط', 'The place from the link');
  String get aboutHere => _('مكان تقريبي', 'Only about here');
  String get noMapLink => _(
        'ما لقينا رابط خريطة في اللي شاركته.',
        "There's no map link in what you shared.",
      );
  String get linkFailed => _(
        'ما انفتح الرابط. تأكد من النت وشاركه مرة ثانية.',
        "The link didn't open. Check your internet and share it again.",
      );
  String get shortLink => _(
        'الرابط المختصر ما ينفتح من المتصفح. ابحث عن المكان باسمه، أو شاركه من تطبيق سربنا على أندرويد.',
        "A short link can't be opened in a browser. Search by name, or share it to Sirbna on Android.",
      );
  String get spotUnknown => _(
        'الرابط ما قال وين المكان بالضبط. حرّك الخريطة له، أو ابحث عنه من فوق.',
        "The link didn't say where the place is. Move the map to it, or search for it above.",
      );
  String get spotAbout => _(
        'هذا مكان تقريبي من الرابط. حرّك الخريطة لين يصير الدبوس على المكان الصح.',
        'The link only told about where it is. Move the map until the pin is on the right spot.',
      );

  // Chat ----------------------------------------------------------------------

  String get chatNote => _('للعائلة بس.', 'For family only.');
  String get chatEmpty => _(
        'أول رسالة عليك. سلّم على السرب!',
        'The first message is yours. Say hello to the flock!',
      );
  String get familyChat => _('العائلة', 'Family');
  String get privateMessage => _('رسالة خاصة', 'Private message');
  String privateNote(String name) =>
      _('خاصة بينك وبين $name.', 'Only between you and $name.');
  String privateEmpty(String name) => _(
        'ما يشوف اللي هنا إلا أنت و$name، حتى المشرف. اكتب أول رسالة.',
        'Only you and $name see what is written here, not even an admin. Say something first.',
      );
  String privateTo(String name) => _('رسالة لـ$name', 'Message $name');

  /// Whose private message an alert is about.
  String privately(String name) => _('$name (خاص)', '$name (private)');
  String get seen => _('شافها', 'Seen');
  String get writeHere => _('اكتب رسالة', 'Write a message');
  String get send => _('إرسال', 'Send');
  String get shareLocation => _('أرسل مكاني الحين', 'Send where I am');
  String get theirLocation => _('مكان وقت الإرسال', 'Location when sent');
  String get openOnMap => _('افتحه على الخريطة', 'Show on the map');
  String get deletedMessage => _('رسالة محذوفة', 'Deleted message');
  String get answer => _('رد', 'Reply');
  String answeringTo(String name) => _('رد على $name', 'Replying to $name');
  String get sending => _('ترسل...', 'Sending...');
  String get notSent => _('ما انرسلت. اضغط للإعادة', 'Not sent. Tap to retry');
  String seenBy(String names) => _('شافها: $names', 'Seen by $names');
  String get seenByAll => _('شافها الكل', 'Seen by everyone');
  String get olderMessages => _('رسائل أقدم', 'Older messages');
  String get newMessage => _('رسالة جديدة', 'New message');
  String get noMyLocation => _(
        'ما عرفنا مكانك للحين. اسمح بالموقع وحاول.',
        "We don't know where you are yet. Allow location and try again.",
      );
  String get chatKept => _(
        'تنحذف الرسائل بعد 180 يوم، والصور والصوت والأماكن المرسلة بعد 30 يوم.',
        'Messages are erased after 180 days. Photos, voice notes and sent locations go after 30.',
      );

  /// A line the server wrote, such as someone joining.
  String system(FamilyMessage m) {
    final who = m.memberName;
    final about = m.extra ?? '';
    return switch (m.text) {
      'joined' => _('انضمام $who للسرب', '$who joined the flock'),
      'left' => _('خروج $who من العائلة', '$who left the family'),
      'removed' => _('إخراج $about من العائلة', '$who removed $about'),
      'returned' => _('رجوع $who للسرب', '$who is back'),
      'renamed' => _('اسم العائلة صار «$about»', 'The family is now “$about”'),
      'return_code' =>
        _('رمز رجوع لـ$about طلّعه $who', '$who made a return code for $about'),
      'admin_on' => _('الإشراف صار مع $about', '$about is now an admin'),
      'admin_off' =>
        _('$about ترك الإشراف', '$about is no longer an admin'),
      'role_deputy' => _('$about: الدور صار نائب المشرف', '$about is now a deputy'),
      'role_member' => _('$about: الدور صار عضو', '$about is now a member'),
      'role_child' => _('$about: الدور صار طفل', '$about is now in child mode'),
      'rights' => _('تعديل صلاحيات $about', 'What $about can do was changed'),
      'battery' =>
        _('بطارية $who وصلت $about%', "$who's battery is at $about%"),
      'going' => _('$who بالطريق إلى $about', '$who is on the way to $about'),
      'going_off' =>
        _('$who ألغى الطريق إلى $about', '$who ended the trip to $about'),
      'got_there' => _('وصول $who إلى $about', '$who arrived at $about'),
      'meet' => _meet(who, about),
      'meet_off' => _('إلغاء اللقاء في $about', 'The meeting at $about is cancelled'),
      'place_new' => _('$who: مكان جديد «$about»', '$who added the place “$about”'),
      'place_changed' =>
        _('$who: تعديل مكان «$about»', '$who changed the place “$about”'),
      'place_gone' =>
        _('$who: حذف مكان «$about»', '$who deleted the place “$about”'),
      'late' => _late(who, about, known: true),
      'late_unknown' => _late(who, about, known: false),
      'speed' => _('سرعة $who وصلت $about كم/س', '$who is driving at $about km/h'),
      _ => '',
    };
  }

  String _meet(String who, String about) {
    final (place, end) = _split(about);
    final seconds = int.tryParse(end);
    final at = seconds == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
    final time = at == null ? '' : ' ${weekday(at.weekday)} ${clock(at)}';
    return _('$who: نتقابل في $place$time', '$who: let’s meet at $place$time');
  }

  String _late(String who, String about, {required bool known}) {
    final (place, time) = _split(about);
    return known
        ? _(
            '$who ما وصل $place. كان المفروض قبل $time',
            '$who isn’t at $place yet. Expected by $time',
          )
        : _(
            'ما نعرف إذا $who وصل $place قبل $time. موقعه ما يوصلنا',
            'We can’t tell whether $who reached $place by $time. Their location isn’t coming through',
          );
  }

  static (String, String) _split(String about) {
    final i = about.lastIndexOf('|');
    return i < 0 ? (about, '') : (about.substring(0, i), about.substring(i + 1));
  }

  String get askedLine => _('وينكم؟', 'Where are you?');
  String get sosLine => _('فزعة!', 'SOS');
  String get sosLineOver => _('فزعة، وانتهت', 'SOS, now over');

  // People --------------------------------------------------------------------

  String battery(int level) => _('البطارية $level%', 'Battery $level%');
  String get callHere => _('مكالمة في سربنا', 'Call in Sirbna');
  String get phoneCall => _('اتصال عادي', 'Phone call');
  String get whatsApp => _('واتساب', 'WhatsApp');
  String get directions => _('الطريق إليه', 'Directions');
  String get makeReturnCode => _('رمز رجوع', 'Return code');
  String get returnHint => _(
        'إذا حذف التطبيق أو غيّر جواله',
        'If they deleted the app or changed phones',
      );
  String get makeAdmin => _('ترقية لمشرف', 'Make admin');
  String makeAdminQuestion(String name) =>
      _('تعطي $name الإشراف؟', 'Make $name an admin?');
  String get adminCan => _('وش يقدر يسوي المشرف؟', 'What can an admin do?');
  String get adminCanNote => _(
        'كل شي في العائلة، ويحدد دور كل شخص وصلاحياته: نائب، عضو، أو طفل. بس ما يشوف المحادثات الخاصة.',
        "Everything in the family, and choose what each person is and can do: deputy, member or child. But an admin can't see private chats.",
      );
  String get roleAndRights => _('الدور والصلاحيات', 'Role and rights');
  String get myRights => _('صلاحياتي', 'What I can do');
  String get myRightsNote =>
      _('يحددها المشرف.', 'An admin decides this.');
  String roleName(Role role) => switch (role) {
        Role.admin => admin,
        Role.deputy => _('نائب المشرف', 'Deputy'),
        Role.member => _('عضو', 'Member'),
        Role.child => _('طفل', 'Child'),
      };
  String roleNote(Role role) => switch (role) {
        Role.admin => _('يقدر على كل شي.', 'Can do everything.'),
        Role.deputy => _(
            'يساعد المشرف: يدير الأماكن والناس والمحادثة.',
            'Helps the admin with places, people and the chat.',
          ),
        Role.member => _(
            'يستخدم كل شي، بدون ما يدير العائلة.',
            'Uses everything, but does not run the family.',
          ),
        Role.child => _(
            'يشارك مكانه ويكلمكم ويطلب فزعة، وما يغيّر شي في العائلة.',
            "Shares a location, talks and can call for help, but can't change the family.",
          ),
      };
  String rightName(Right right) => switch (right) {
        Right.places => _('إضافة الأماكن وتعديلها', 'Add and change places'),
        Right.invite => _('دعوة ناس للعائلة', 'Invite people'),
        Right.checks => _('تحديد مواعيد الوصول', 'Set arrival times'),
        Right.meet => _('تحديد مكان اللقاء', 'Set a meeting place'),
        Right.messages =>
          _('حذف رسائل غيره في محادثة العائلة', "Delete others' messages"),
        Right.people => _('إخراج شخص من العائلة', 'Remove people'),
        Right.family => _(
            'تغيير اسم العائلة وحد السرعة',
            'Change the family name and speed limit',
          ),
        Right.leave => _('الخروج من العائلة', 'Leave the family'),
      };
  String get rightsBack => _('إعادة ضبط الصلاحيات', 'Reset to default');
  String get rightsTold => _(
        'العائلة تعرف إن الصلاحيات تغيّرت، وكل واحد يشوف صلاحياته في «حسابي».',
        'The family is told that this changed, and everyone sees their own rights under “Me”.',
      );
  String get onlyAdmin => _(
        'أنت المشرف الوحيد. عشان تترك الإشراف، افتح اسم شخص ثاني، ثم «الدور والصلاحيات»، واختر «مشرف» أول.',
        "You're the only admin. To step down, open someone else's name, then “Role and rights”, and pick “Admin” first.",
      );
  String get stepDown => _('اترك الإشراف', 'Step down as admin');
  String get stepDownQuestion => _('تترك الإشراف؟', 'Step down as admin?');
  String get stepDownNote => _(
        'تبقى في العائلة مثل ما أنت. وإذا بغيته يرجع لك، يرجّعه لك مشرف ثاني.',
        'You stay in the family as you are. Another admin can make you one again.',
      );
  String get manageFamily => _('إدارة العائلة', 'Manage the family');
  String people(int count) => switch (count) {
        1 => _('شخص واحد', '1 person'),
        2 => _('شخصين', '2 people'),
        <= 10 => _('$count أشخاص', '$count people'),
        _ => _('$count شخص', '$count people'),
      };
  String get sameSpot => _('في نفس المكان', 'In the same spot');
  String get showOnMap => _('عرض على الخريطة', 'Show on the map');
  String together(String place) =>
      _('السرب كله هنا: $place', 'The whole flock is here: $place');
  String get removeAdmin => _('شيل الإشراف', 'Remove as admin');
  String get removeFromFamily => _('إخراج من العائلة', 'Remove from family');
  String removeQuestion(String name) =>
      _('تخرج $name من العائلة؟', 'Remove $name from the family?');
  String get removeNote => _(
        'ينحذف مكانه وسجله ورسائله، ويتغيّر رمز الدعوة عشان ما يرجع بالقديم.',
        'Their location, history and messages are erased, and the invite code changes so the old one stops working.',
      );
  String get admin => _('مشرف', 'Admin');
  String get noNumber => _(
        'ما أضاف رقم جواله. يضيفه من «حسابي».',
        "They haven't added a phone number. They can, under “Me”.",
      );
  String returnFor(String name) => _('رمز رجوع لـ$name', 'Return code for $name');
  String get returnForNote => _(
        'أرسله لصاحبه بس. يكتبه في «أرجع لعائلتي»، فيرجع بنفس اسمه وسجله، ويطلع من جواله القديم. محادثاته الخاصة القديمة ما تنفتح بهذا الرمز، عشان تبقى خاصة. يشتغل مرة وحدة، ولمدة يوم.',
        "Send it only to them. They enter it under “I'm coming back” and return with their name and history. Their old phone is signed out. Their earlier private chats don't open with this code, so that they stay private. It works once, for one day.",
      );
  String get cantOpen =>
      _('ما قدرنا نفتحه على هذا الجوال.', "Couldn't open that on this phone.");

  // Me ------------------------------------------------------------------------

  String get profile => _('اسمك وشكلك', 'Your name and look');
  String get profileNote => _(
        'كذا تظهر لعائلتك على الخريطة وفي المحادثة.',
        'How your family sees you on the map and in chat.',
      );
  String get addPhoto => _('أضف صورتك', 'Add your photo');
  String get changePhoto => _('غيّر الصورة', 'Change the photo');
  String get removePhoto => _('شيل الصورة', 'Remove the photo');
  String get takePhoto => _('التقط صورة', 'Take a photo');
  String get fromGallery => _('اختر من الصور', 'Choose from your photos');
  String get framePhoto => _('ظبّط صورتك', 'Frame your photo');
  String get framePhotoNote => _(
        'حرّكها بأصبعك، وكبّرها بأصبعين. ما يشوفها غير عائلتك.',
        'Drag to move it, pinch to zoom. Only your family sees it.',
      );
  String get usePhoto => _('استخدمها', 'Use this photo');
  String get photoFailed => _(
        'ما قدرنا نفتح الصورة. اسمح للتطبيق بالكاميرا والصور، أو جرّب صورة ثانية.',
        "Couldn't open the photo. Allow the camera and photos, or try another picture.",
      );
  String get firstSteps => _('كمّل سربك', 'Finish setting up');
  String get stepPhoto => _('أضف صورتك', 'Add your photo');
  String get stepInvite => _('ادعُ أول شخص من عائلتك', 'Invite your first person');
  String get stepPlace => _('احفظ البيت أو المدرسة', 'Save home or school');
  String get stepReturn => _('احفظ رمز الرجوع', 'Keep your return code');
  String get letters => _('حروف', 'Letters');
  String get phone => _('رقم الجوال (اختياري)', 'Phone number (optional)');
  String get phoneNote => _(
        'عشان تتصل عليك عائلتك بضغطة. ما يشوفه غيرهم.',
        'So your family can call you with one tap. Only they see it.',
      );
  String get badPhone => _('الرقم مو صحيح', "That number doesn't look right");
  String get sharing => _('مشاركة مكاني', 'Sharing my location');
  String pausedUntil(String time) =>
      _('مشاركتك متوقفة لين $time', 'Paused until $time');
  String get pausedOpen => _('مشاركتك متوقفة', 'Sharing is paused');
  String get resume => _('رجّع المشاركة', 'Resume sharing');
  String get myReturnCode => _('رمز الرجوع', 'My return code');
  String get myReturnNote => _(
        'احفظه برا التطبيق، في الملاحظات مثلاً. لو حذفت التطبيق أو ضاع جوالك، يرجّعك لعائلتك بنفس اسمك وسجلك ورسائلك، وما تضبط شي من جديد.',
        'Keep it outside the app, such as in your notes. If you delete the app or lose your phone, it brings you back with the same name, history and messages. Nothing to set up again.',
      );
  String get returnWarning => _(
        'لا تعطيه أحد. اللي معه الرمز يدخل بدالك.',
        "Don't share it. Whoever has it can enter as you.",
      );
  String get returnOnce => _(
        'رمزك ثابت وما يتغيّر، حتى بعد ما ترجع به. احفظه مرة وحدة.',
        'Your code stays the same, also after you use it. You only need to keep it once.',
      );
  String get changeCode => _('غيّر رمزي', 'Change my code');
  String get changeCodeQuestion => _('تغيّر رمز الرجوع؟', 'Change your return code?');
  String get changeCodeNote => _(
        'غيّره بس إذا أحد ثاني شافه. القديم ما عاد يشتغل، فاحفظ الجديد بداله.',
        'Only needed if someone else has seen it. The old one stops working, so keep the new one instead.',
      );
  String get familySettings => _('العائلة', 'Family');
  String get renameFamily => _('غيّر اسم العائلة', 'Rename the family');
  String get language => _('اللغة', 'Language');
  String get appearance => _('المظهر', 'Appearance');
  String get auto => _('مثل الجوال', 'Same as phone');
  String get light => _('نهاري', 'Light');
  String get dark => _('ليلي', 'Dark');
  String get alerts => _('التنبيهات', 'Alerts');
  String get alertsPlaces => _('الوصول والخروج', 'Arrivals and departures');
  String get alertsChat => _('رسائل المحادثة', 'Chat messages');
  String get alertsSounds => _('الأصوات', 'Sounds');
  String get alertSounds => _('أصوات التنبيهات', 'Alert sounds');
  String get alertSoundsNote =>
      _('نغمات قصيرة وهادية. اضغط واسمع.', 'Short, quiet tones. Tap to listen.');
  String soundFor(SoundKind kind) => switch (kind) {
        SoundKind.chat => _('الرسائل', 'Messages'),
        SoundKind.place => _('الوصول', 'Arrivals'),
        SoundKind.ring => _('المكالمات', 'Calls'),
      };
  String soundName(String choice) => switch (choice) {
        'harp' => _('قيثارة', 'Harp'),
        'marimba' => _('ماريمبا', 'Marimba'),
        'piano' => _('بيانو', 'Piano'),
        'bell' => _('جرس صغير', 'Little bell'),
        classicSound => _('النغمة القديمة', 'The old tone'),
        _ => _('منوّع', 'Mixed'),
      };
  String get mixedNote => _('كل مرة نغمة غير.', 'Another tone each time.');
  String get sosSoundNote => _(
        'كل صوت له أكثر من نغمة، وتتغير كل مرة. صوت الفزعة ثابت، عشان ما يختلط بغيره.',
        'Each sound has several tones, and they change each time. The SOS sound stays the same, so that it is never mistaken.',
      );
  String get alertsAlways => _(
        'الفزعة والمكالمات تنبّهك دايم.',
        'SOS and calls always alert you.',
      );
  String get howItWorks => _('كيف يشتغل سربنا؟', 'How does Sirbna work?');
  String get about => _('عن سربنا والتراخيص', 'About and licenses');
  String get leave => _('الخروج من العائلة', 'Leave the family');
  String get leaveQuestion => _('تطلع من العائلة؟', 'Leave the family?');
  String get leaveNote => _(
        'نحذف مكانك وسجلك ورسائلك، وما ينفع بعدها رمز الرجوع. تغيّر جوالك بس؟ لا تطلع، استخدم رمز الرجوع.',
        "Your location, history and messages are erased, and your return code stops working. Just changing phones? Don't leave, use your return code.",
      );
  String leaveAdmin(String name) => _(
        'أنت المشرف الوحيد، فيصير الإشراف مع $name.',
        "You're the only admin, so $name becomes the admin.",
      );
  String get leaveLast => _(
        'أنت آخر واحد في العائلة. نقدر نحفظها لك سبعة أيام، ترجع لها بضغطة إذا غيّرت رايك. بعدها تنحذف بكل اللي فيها.',
        "You're the last one in the family. We can keep it for seven days, so you can take it back with one tap. After that it is erased with everything in it.",
      );
  String get leaveAndKeep => _('اطلع واحفظها 7 أيام', 'Leave, keep it 7 days');
  String get eraseNow => _('احذفها الحين', 'Erase it now');
  String keptFamily(String name) => _('«$name» محفوظة لك', '“$name” is kept for you');
  String keptDays(int days) => switch (days) {
        <= 1 => _('باقي لها أقل من يوم، وبعدها تنحذف.', 'Less than a day left, then it is erased.'),
        2 => _('باقي لها يومين، وبعدها تنحذف.', '2 days left, then it is erased.'),
        _ => _('باقي لها $days أيام، وبعدها تنحذف.', '$days days left, then it is erased.'),
      };
  String get takeItBack => _('رجّع عائلتي', 'Take my family back');
  String get leaveNow => _('اطلع واحذف', 'Leave and erase');

  // Invite --------------------------------------------------------------------

  String get invite => _('دعوة للعائلة', 'Invite to the family');
  String get inviteNote => _(
        'أرسل الرمز لشخص من عائلتك. ينزّل التطبيق، يختار «معي دعوة»، ويكتبه.',
        'Send the code to someone in your family. They get the app, choose “I was invited”, and enter it.',
      );
  String get codeExpired => _('انتهى الرمز', 'Code expired');
  String codeLeft(int days) => switch (days) {
        < 1 => _('ينتهي اليوم.', 'Expires today.'),
        1 => _('باقي له يوم واحد.', '1 day left.'),
        2 => _('باقي له يومين.', '2 days left.'),
        _ => _('باقي له $days أيام.', '$days days left.'),
      };
  String get codeCare => _(
        'أي أحد معه الرمز يقدر يدخل ويشوف أماكنكم. لا تنشره.',
        'Anyone with the code can join and see where you are. Keep it private.',
      );
  String get sendWhatsApp => _('أرسلها بالواتساب', 'Send on WhatsApp');
  String get copyInvite => _('انسخ الدعوة', 'Copy the invite');
  String get newCode => _('رمز جديد يلغي القديم', 'New code (cancels this one)');
  String inviteText(String family, String code) => _(
        'انضموا لـ«$family» على سربنا.\n\nللأندرويد: $downloadUrl\n\nللآيفون، افتحوه من سفاري وأضيفوه للشاشة الرئيسية: $webUrl?code=$code\n\nاختاروا «معي دعوة»، والرمز: $code',
        'Join “$family” on Sirbna.\n\nAndroid: $downloadUrl\n\niPhone, open in Safari and add to your Home Screen: $webUrl?code=$code\n\nChoose “I was invited” and enter: $code',
      );
  String get updateOut => _(
        'فيه نسخة جديدة. تنزل فوق الحالية، ولا تحذف شي.',
        'A new version is out. It installs over this one, so nothing is lost.',
      );
  String get updateTitle => _('فيه تحديث جديد لسربنا', 'Sirbna has an update');
  String get updateBody => _(
        'افتح التطبيق واضغط «حدّث». ينزل فوق الحالي، ولا يحذف شي.',
        'Open the app and tap “Update”. It installs over this one, so nothing is lost.',
      );
  String get channelUpdates => _('التحديثات', 'Updates');
  String get updateWeb => _('فيه نسخة جديدة من سربنا.', 'A new version of Sirbna is out.');
  String get updateNow => _('حدّث', 'Update');
  String get alwaysOn => _('سربنا وهو مقفول', 'When Sirbna is closed');
  String get alwaysOnNote => _(
        'عشان توصلك الفزعة والمكالمات والرسائل، وتشوف عائلتك مكانك، حتى لو قفلت التطبيق أو أعدت تشغيل الجوال، اسمح بهذي:',
        'To get SOS, calls and messages, and for your family to see you, also when you close the app or restart your phone, allow these:',
      );
  String get alwaysOnDone => _(
        'كل شي مضبوط. سربنا يوصلك وهو مقفول.',
        'All set. Sirbna reaches you while it is closed.',
      );
  String get alwaysOnPhones => _(
        'في سامسونج وشاومي وهواوي وأوبو، افتح إعدادات التطبيق وتأكد إن البطارية «بدون قيود» والتشغيل التلقائي مسموح. وتوقيف التطبيق بالقوة من الإعدادات يوقف كل شي لين تفتحه.',
        'On Samsung, Xiaomi, Huawei and Oppo, open the app settings and check that battery is “Unrestricted” and auto-start is allowed. Force-stopping the app in the settings stops everything until you open it.',
      );
  String get alwaysOnWebNote => _(
        'عشان توصلك الفزعة والمكالمات والرسائل والوصول وسربنا مقفول، اسمح بالإشعارات:',
        'To get SOS, calls, messages and arrivals while Sirbna is closed, allow notifications:',
      );
  String get alwaysOnWeb => _(
        'مكانك أنت يتحدّث وسربنا مفتوح بس. الآيفون والمتصفحات ما تسمح بأكثر من كذا.\n\nالإشعار يمر عن خدمة أبل أو المتصفح، ومشفّر: ما يقدرون يقرونه.',
        'Your own location still updates only while Sirbna is open. iPhones and browsers allow no more than that.\n\nAlerts travel through Apple’s or the browser’s service. They are encrypted, so it can’t read them.',
      );
  String get finishAlwaysOn => _(
        'خطوة باقية عشان يشتغل وهو مقفول',
        'One step left to work while closed',
      );
  String get allow => _('اسمح', 'Allow');
  String get needNotifications => _('الإشعارات', 'Notifications');
  String get needNotificationsNote => _(
        'بدونها ما يطلع لك شي وأنت برا التطبيق.',
        "Without them, nothing shows while you're outside the app.",
      );
  String get needLocation => _('الموقع طول الوقت', 'Location all the time');
  String get needLocationNote => _(
        'اختر «السماح طوال الوقت». وتقدر تغيّره من إعدادات الجوال متى ما تبي.',
        'Choose “Allow all the time”. You can turn it off in the phone settings whenever you want.',
      );
  String get needBattery => _('البطارية بدون قيود', 'Unrestricted battery');
  String get needBatteryNote => _(
        'عشان الجوال ما يوقّف سربنا وهو مقفول. يستهلك بطارية أكثر شوي.',
        "So the phone doesn't stop Sirbna while it is closed. It uses a little more battery.",
      );
  String get watchChannel => _('سربنا وهو مقفول', 'While Sirbna is closed');
  String get watchTitle => _('سربنا معك', 'Sirbna is with you');
  String get watchText => _(
        'يسمع لعائلتك ويشارك مكانك.',
        'Listening for your family and sharing your location.',
      );
  String get tapToAnswer => _('اضغط عشان ترد', 'Tap to answer');

  /// One line about a message, as an alert shows it.
  String messageLine(FamilyMessage m) => switch (m.kind) {
        MessageKind.system => system(m),
        MessageKind.ask => whereAreYou,
        MessageKind.location =>
          (m.text ?? '').isEmpty ? theirLocation : m.text!,
        MessageKind.sos => sosLine,
        _ => mediaWord(m) ?? quick(m.text ?? ''),
      };
  String get openSettings => _('افتح الإعدادات', 'Open settings');
  String get callBack => _('اتصل', 'Call');
  static const downloadUrl =
      'https://github.com/yasorob/Sirbna/releases/download/preview/sirbna.apk';
  static const webUrl = 'https://yasorob.github.io/Sirbna/';

  // Home screen widgets -------------------------------------------------------

  String get widgets => _('ودجت الشاشة الرئيسية', 'Home screen widgets');
  String get widgetsNote => _(
        'سربنا قدامك بدون ما تفتح التطبيق.',
        'Sirbna in view, without opening the app.',
      );
  String widgetName(HomeWidgetKind kind) => switch (kind) {
        HomeWidgetKind.family => _('العائلة', 'Family'),
        HomeWidgetKind.ask => whereAreYou,
        HomeWidgetKind.sos => channelSos,
        HomeWidgetKind.bar => _('أزرار سربنا', 'Sirbna buttons'),
        HomeWidgetKind.fine => _('طمّنهم', "Let them know"),
        HomeWidgetKind.call => _('كلّمهم', 'Call them'),
        HomeWidgetKind.chat => _('آخر الرسائل', 'Last messages'),
      };
  String widgetNote(HomeWidgetKind kind) => switch (kind) {
        HomeWidgetKind.family => _(
            'كل واحد وين هو الحين، وبطاريته. كبّره إذا العائلة أكبر.',
            'Where everyone is, and their battery. Make it taller for a bigger family.',
          ),
        HomeWidgetKind.ask => _(
            'يسأل العائلة كلها بضغطة، بدون ما يفتح التطبيق.',
            'Asks the whole family with one tap, without opening the app.',
          ),
        HomeWidgetKind.sos => _(
            'يفتح زر الفزعة على طول، وتضغطه ثلاث ثواني. كذا ما ينرسل بالغلط.',
            'Opens the SOS button right away, to hold for three seconds. That way it is never sent by accident.',
          ),
        HomeWidgetKind.bar => _(
            'وينكم، وبالطريق، ونتقابل، والفزعة، في صف واحد.',
            'Where are you, on my way, meet up and SOS, in one row.',
          ),
        HomeWidgetKind.fine => _(
            'كل شي تمام، بالبيت، أو وصلت. ضغطة وحدة وتوصل للعائلة.',
            'All good, at home, or I arrived. One tap tells the family.',
          ),
        HomeWidgetKind.call => _(
            'وجوه العائلة قدامك. اضغط على أي واحد تكلّمه على طول.',
            'The faces of your family. Tap one to call right away.',
          ),
        HomeWidgetKind.chat => _(
            'آخر كلام العائلة بدون ما تفتح التطبيق.',
            'The latest from the family chat, without opening the app.',
          ),
      };
  String get widgetSaid => _('وصلتهم', 'They know');
  String get widgetSaying => _('نرسلها...', 'Sending...');
  String get widgetNoLines => _('ما فيه رسائل جديدة', 'No new messages');
  String get addWidget => _('أضفه', 'Add');
  String get widgetByHand => _(
        'اضغط مطوّل على مكان فاضي في الشاشة الرئيسية، ثم «ودجت»، واختر سربنا.',
        'Press and hold an empty spot on your home screen, then “Widgets”, and pick Sirbna.',
      );
  String get widgetPrivacy => _(
        'اللي يشوف شاشتك الرئيسية يشوف ودجت العائلة والرسائل بعد. الرسائل الخاصة ما تطلع فيه.',
        'Whoever sees your home screen also sees the family and messages widgets. Private messages are never shown there.',
      );
  String lastSeen(String time) => _('آخر ظهور $time', 'Last seen $time');
  String get widgetAskShort => _('وينكم؟', 'Ask');
  String get widgetSosWord => _('فزعة', 'SOS');
  String get widgetAsked => _('سألناهم', 'Asked');
  String get widgetFailed => _('ما فيه نت', 'No internet');
  String get widgetOpen => _('افتح سربنا', 'Open Sirbna');

  // SOS -----------------------------------------------------------------------

  String get sosButton => _('فزعة', 'SOS');
  String get sosHold => _('اضغط ثلاث ثواني', 'Hold for three seconds');
  String get sosSending => _('نرسل الحين...', 'Sending...');
  String get sosSent => _('أرسلنا فزعتك للعائلة', 'Your SOS was sent');
  String get sosFailed => _(
        'ما قدرنا نرسل. اتصل بأحد الحين.',
        "Couldn't send it. Call someone now.",
      );
  String get sosSentNote => _(
        'أرسلناه لعائلتك ومعه مكانك. اتصل بأحد منهم بعد، ممكن جواله بدون نت.',
        "We sent it to your family, with where you are. Call one of them too: their phone may be offline.",
      );
  String get sosCancel => _('أنا بخير، ألغِ الفزعة', "I'm fine, cancel the SOS");
  String get sosCancelNote => _(
        'الإلغاء يوقفه عند الكل، ويوصلهم إنك بخير.',
        'Cancelling stops it for everyone and tells them you are fine.',
      );
  String get sosTrial => _(
        'يحتاج نت عندك وعندهم. لا تعتمد عليه لحاله.',
        "It needs internet on your phone and theirs. Don't rely on it alone.",
      );
  String get sosNotPolice => _(
        'ما يتصل بالإسعاف ولا الشرطة. في الخطر، اتصل بالطوارئ أول.',
        "It doesn't call an ambulance or the police. In danger, call emergency services first.",
      );
  String get sosSend => _('اطلب فزعة العائلة', 'Send an SOS to the family');
  String sosFrom(String name) => _('فزعة! $name بحاجتكم', 'SOS from $name');
  String sosOver(String name) => _('انتهت فزعة $name', "$name's SOS is over");
  String get sosOverNote => _(
        'الفزعة انتهت. تطمّن عليهم باتصال.',
        'It is no longer active. Give them a call to be sure.',
      );
  String get placeUnknown => _('المكان مو معروف.', 'Location unknown.');
  String get sosCallNow => _(
        'اتصلوا الحين. لو فيه خطر، اتصلوا بالطوارئ.',
        'Call now. If there is danger, call emergency services.',
      );
  String get sosSeen => _('شفته، سكّر التنبيه', 'I saw it, close');
  String get thankGod => _('الحمد لله', 'Good');

  // Calls ---------------------------------------------------------------------

  String get calling => _('يرن...', 'Ringing...');
  String get connecting => _('نوصلكم ببعض...', 'Connecting...');
  String callFrom(String name) => _('مكالمة من $name', 'Call from $name');
  String missedCall(String name) =>
      _('مكالمة فائتة من $name', 'Missed call from $name');
  String get accept => _('رد', 'Answer');
  String get decline => _('رفض', 'Decline');
  String get hangUp => _('إنهاء', 'End');
  String get mute => _('كتم', 'Mute');
  String get speaker => _('السماعة', 'Speaker');
  String get callEnded => _('انتهت المكالمة', 'Call ended');
  String get callDeclined => _('المكالمة ما انقبلت', 'Call declined');
  String get callNoAnswer => _(
        'ما فيه رد.',
        'No answer.',
      );
  String get callFailed => _(
        'شبكة الجوال ما سمحت بالمكالمة. جرّبوا الواي فاي، أو اتصال عادي.',
        "Your network didn't allow the call. Try Wi-Fi, or a normal phone call.",
      );
  String get callNoMic => _(
        'اسمح للتطبيق بالمايكروفون عشان تشتغل المكالمة.',
        'Allow the microphone for calls to work.',
      );
  String get callStay => _(
        'خلّ التطبيق مفتوح قدامك أثناء المكالمة.',
        'Keep the app open during the call.',
      );

  String get callGoesOn => _(
        'تقدر تطلع من التطبيق، والمكالمة تكمل.',
        'You can leave the app. The call goes on.',
      );
  String get shrinkCall => _('صغّر المكالمة', 'Minimize the call');
  String inCallWith(String name) => _('مكالمة مع $name', 'On a call with $name');
  String get callOn => _('مكالمة شغّالة', 'Call in progress');
  String get channelCallOn => _('المكالمة الشغّالة', 'Call in progress');
  String get callLog => _('المكالمات', 'Calls');
  String get callsMissed => _('الفائتة', 'Missed');
  String get callMissed => _('فائتة', 'Missed');
  String get callNoAnswerShort => _('بدون رد', 'No answer');
  String get callDeclinedShort => _('مرفوضة', 'Declined');
  String get callsEmpty => _(
        'ما فيه مكالمات للحين.',
        'No calls yet.',
      );

  // Notifications -------------------------------------------------------------

  String get channelSos => _('الفزعة', 'SOS');
  String get channelCalls => _('المكالمات', 'Calls');
  String get channelChat => _('المحادثة', 'Chat');
  String get channelPlaces => _('الوصول والخروج', 'Arrivals and departures');
  String get serviceTitle => _('سربنا شغّال', 'Sirbna is on');
  String get serviceText => _(
        'مكانك يوصل لعائلتك.',
        'Your family can see where you are.',
      );
  String get serviceChannel => _('مشاركة الموقع', 'Location sharing');

  // Help ----------------------------------------------------------------------

  List<(IconKey, String, String)> get help => [
        (
          IconKey.home,
          _('الشاشة الرئيسية', 'The main screen'),
          _(
            'اسحب اللوحة لفوق تشوف تفاصيل كل واحد وبطاريته، ولتحت تبقى الخريطة بس. ضغطة على مكان فاضي في الخريطة تسوي نفس الشي. والباقي كله ورا زر الزائد: بالطريق، ونتقابل، وأضف مكان، والسجل.',
            'Pull the panel up for more about each person and their battery, or down to leave only the map. A tap on an empty spot of the map does the same. Everything else is behind the plus: on my way, meet up, add a place and the history.',
          ),
        ),
        (
          IconKey.ask,
          _('زر «وينكم؟»', 'The “Where are you?” button'),
          _(
            'بدل ما تتصل على كل واحد، تضغطه مرة. يطلع السؤال عند العائلة كلها، ويختارون رد جاهز بضغطة. ردودهم تظهر لك جنب أسمائهم وفي المحادثة.',
            'Instead of calling everyone, tap it once. The whole family gets the question and picks a ready answer. Their answers show next to their names and in the chat.',
          ),
        ),
        (
          IconKey.sos,
          _('زر الفزعة', 'The SOS button'),
          _(
            'تضغطه ثلاث ثواني، فيوصل العائلة تنبيه أحمر ومعه مكانك. إذا صرت بخير، ارجع للزر واضغط «أنا بخير»، فيختفي عند الكل. واللي يسكّر التنبيه على جواله ما يرجع يطلع له.',
            "Hold it for three seconds and your family gets a red alert with where you are. When you're fine, open it again and tap “I'm fine”: it disappears for everyone. Closing the alert on your phone closes it for good.",
          ),
        ),
        (
          IconKey.comeBack,
          _('حذفت التطبيق أو غيّرت جوالك؟', 'Deleted the app or changed phones?'),
          _(
            'ما يضيع شي. افتح التطبيق الجديد واختر «أرجع لعائلتي»، واكتب رمز الرجوع. ما حفظته؟ يطلّعه لك أي أحد من عائلتك من صفحة اسمك.',
            "Nothing is lost. Open the app, choose “I'm coming back”, and enter your return code. Didn't keep it? Anyone in your family can make one from your page.",
          ),
        ),
        (
          IconKey.admin,
          adminCan,
          _(
            '$adminCanNote إذا طلع المشرف الوحيد، ينتقل الإشراف لأقدم شخص في العائلة.',
            '$adminCanNote If the only admin leaves, whoever has been in the family the longest takes over.',
          ),
        ),
        (
          IconKey.private,
          _('المحادثة الخاصة', 'Private chat'),
          _(
            'من فوق المحادثة اختر اسم الشخص، أو افتح صفحته واضغط «رسالة خاصة». ما يشوفها في سربنا إلا أنتم الاثنين، حتى المشرف. إذا خرج واحد منكم من العائلة، تنحذف. ورمز رجوع طلّعه لك غيرك ما يفتح القديم منها. رمزك أنت يفتحه.\n\nهي مو مشفّرة من جوال لجوال، فاللي يدير سيرفر سربنا يقدر يوصلها. لا ترسل فيها كلمات سر.',
            'Pick someone at the top of the chat, or open their page and tap “Private message”. In Sirbna only the two of you see it, not even an admin. If one of you leaves the family, it is erased. A return code that someone else made for you doesn’t open the earlier ones. Your own code does.\n\nIt is not encrypted from phone to phone, so whoever runs Sirbna’s server could reach it. Don’t send passwords there.',
          ),
        ),
        (
          IconKey.call,
          _('المكالمات', 'Calls'),
          _(
            'المكالمة داخل سربنا مجانية وتمشي على النت، والصوت يروح من جوال لجوال. بعض شبكات الجوال تمنعها، ووقتها جرّبوا الواي فاي أو اتصال عادي.',
            'Calls in Sirbna are free and use the internet, with the sound going from phone to phone. Some mobile networks block this: then try Wi-Fi or a normal call.',
          ),
        ),
        (
          IconKey.map,
          _('البحث على الخريطة', 'Searching the map'),
          _(
            'ابحث عن أي مكان من فوق الخريطة، أو اضغط مطوّل على أي نقطة تحط دبوس وتعرف وش فيها. تقدر ترسلها للعائلة أو تحفظها. وعشان تشوف المطاعم والكافيهات وغيرها، حط دبوس أو اختر شخص على الخريطة، وتطلع لك اللي حوله. البحث من خدمة Photon المجانية: يوصلها اللي كتبته والمنطقة اللي على الخريطة، وما توصلها أسماؤكم. وعنوان الشخص ما ينطلب إلا إذا ضغطت «وش العنوان؟».',
            "Search for any place from the top of the map, or press and hold anywhere to drop a pin and see what is there. You can send it to the family or save it. For food, coffee and the rest, drop a pin or pick a person on the map, and you get what is around them. The search is Photon, a free service: it gets what you typed and the area on the map, never your names. A person's address is only looked up when you tap “What’s the address?”.",
          ),
        ),
        (
          IconKey.places,
          _('الأماكن من خرائط قوقل', 'Places from Google Maps'),
          _(
            'على الأندرويد: افتح المكان في خرائط قوقل، واضغط «مشاركة»، واختر سربنا. يفتح باسمه ومكانه، وتحفظه بضغطة. جوالك يفتح الرابط من قوقل عشان يعرف وين المكان.',
            'On Android: open the place in Google Maps, tap “Share” and pick Sirbna. It opens with its name and spot, ready to save. Your phone opens the link at Google to learn where it leads.',
          ),
        ),
        (
          IconKey.way,
          _('بالطريق، ونتقابل، وطريق اليوم', 'On my way, meeting up, and the day route'),
          _(
            'تلقاها ورا زر الزائد على الخريطة. «أنا بالطريق» توري العائلة وين رايح وكم باقي لك، ويوصلهم خبر إذا وصلت. و«نتقابل» تحدد مكان ووقت، وكل واحد يقول جاي أو ما يقدر. $etaNote\n\n«طريق اليوم» شغّال من البداية، ويوري الطريق والوقفات بعناوينها. كل واحد يقدر يوقّفه لنفسه من صفحته، وينحذف بعد 30 يوم. العناوين من خدمة Photon: يوصلها مكان الوقفة بس، بدون اسم أحد. وتنبيه التأخير تلقاه في «الأماكن».',
            'They are behind the plus on the map. “On my way” shows your family where you are going and about how long is left, and tells them when you arrive. “Meet up” sets a place and a time, and everyone says whether they are coming. $etaNote\n\n“Day route” is on from the start and shows the way and the stops with their addresses. Everyone can stop it for themselves, on their own page, and it is erased after 30 days. The addresses come from Photon, which gets only the spot, never a name. Late alerts are under “Places”.',
          ),
        ),
        (
          IconKey.gps,
          _('دقة المكان', 'How exact locations are'),
          _(
            'الـGPS يخطي عادةً كم متر، وأكثر داخل البيوت. عشان كذا، اللي بينهم أقل من 40 متر نجمعهم على دبوس واحد. لأدق نتيجة، اسمح بـ«الموقع الدقيق» وخلّ الواي فاي شغّال.',
            'GPS is usually off by a few meters, and more indoors. So people within 40 meters share one pin. For the best result, allow “precise location” and keep Wi-Fi on.',
          ),
        ),
        (
          IconKey.battery,
          alwaysOn,
          '$alwaysOnNote ${_('الإشعارات، والموقع طول الوقت، والبطارية بدون قيود. تلقاها كلها في «حسابي»، ثم «التنبيهات والأصوات».', 'notifications, location all the time, and unrestricted battery. They are all under “Me”, then “Alerts and sounds”.')}\n\n$alwaysOnPhones',
        ),
        (
          IconKey.iphone,
          _('سربنا على الآيفون', 'Sirbna on an iPhone'),
          _(
            'افتحه من سفاري، واضغط زر المشاركة، ثم «إضافة إلى الشاشة الرئيسية». افتحه من الشاشة الرئيسية، ومن «حسابي» افتح «التنبيهات والأصوات»، ثم «سربنا وهو مقفول» واسمح بالإشعارات، فتوصلك التنبيهات وهو مقفول. يحتاج iOS 16.4 أو أحدث. مكانك أنت يتحدّث وسربنا مفتوح بس، لأن الآيفون ما يسمح بغير كذا.',
            "Open it in Safari, tap Share, then “Add to Home Screen”. Open it from there, go to “Me”, “Alerts and sounds”, then “When Sirbna is closed”, and allow notifications: alerts then reach you while it is closed. It needs iOS 16.4 or newer. Your own location updates only while Sirbna is open, because an iPhone allows no more.",
          ),
        ),
        (
          IconKey.bell,
          _('التنبيهات', 'Alerts'),
          _(
            'على الأندرويد توصلك حتى لو التطبيق مقفول، إذا كمّلت «سربنا وهو مقفول». على الآيفون لازم تضيفه للشاشة الرئيسية وتسمح بالإشعارات. وكلها تحتاج نت، فلا تعتمدوا عليها لحالها في الطوارئ.',
            "On Android they reach you even with the app closed, once you finish “When Sirbna is closed”. On an iPhone, add Sirbna to your Home Screen and allow notifications. They all need internet, so don't rely on them alone in an emergency.",
          ),
        ),
      ];
}

/// Which icon a help topic shows.
enum IconKey {
  home,
  places,
  private,
  ask,
  sos,
  comeBack,
  admin,
  battery,
  iphone,
  call,
  map,
  way,
  gps,
  bell,
}

/// "14:05", the same in both languages.
String clock(DateTime at) => '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';
