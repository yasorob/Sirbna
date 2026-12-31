// What an alert says, in the reader's language. The app words the same lines
// in lib/l10n/strings.dart.

export type Note = {
  kind: string; // a message's kind, or 'event', 'call' or 'missed'
  name: string;
  body?: string | null;
  extra?: string | null;
  place?: string | null;
  type?: string | null;
  private?: boolean | null; // for one person only
};

const quick: Record<string, [string, string]> = {
  '#home': ['بالبيت', 'At home'],
  '#work': ['بالدوام', 'At work'],
  '#road': ['بالطريق', 'On my way'],
  '#fine': ['كل شي تمام', 'All good'],
  '#safe': ['الحمد لله على السلامة', 'Glad you made it'],
  '#ok': ['أنا بخير، لغيت الفزعة', "I'm fine, I cancelled the SOS"],
  '#arrived': ['وصلت', 'I arrived'],
  '#call': ['اتصل عليّ', 'Call me'],
  '📷': ['📷 صورة', '📷 Photo'],
  '🎤': ['🎤 رسالة صوتية', '🎤 Voice note'],
};

function split(about: string): [string, string] {
  const i = about.lastIndexOf('|');
  return i < 0 ? [about, ''] : [about.slice(0, i), about.slice(i + 1)];
}

function system(n: Note): [string, string] | null {
  const who = n.name;
  const about = n.extra ?? '';
  const [place, time] = split(about);
  switch (n.body) {
    case 'joined': return [`انضمام ${who} للسرب`, `${who} joined the flock`];
    case 'left': return [`خروج ${who} من العائلة`, `${who} left the family`];
    case 'removed': return [`إخراج ${about} من العائلة`, `${who} removed ${about}`];
    case 'returned': return [`رجوع ${who} للسرب`, `${who} is back`];
    case 'renamed': return [`اسم العائلة صار «${about}»`, `The family is now “${about}”`];
    case 'return_code': return [`رمز رجوع لـ${about} طلّعه ${who}`, `${who} made a return code for ${about}`];
    case 'battery': return [`بطارية ${who} وصلت ${about}%`, `${who}'s battery is at ${about}%`];
    case 'going': return [`${who} بالطريق إلى ${about}`, `${who} is on the way to ${about}`];
    case 'going_off': return [`${who} ألغى الطريق إلى ${about}`, `${who} ended the trip to ${about}`];
    case 'got_there': return [`وصول ${who} إلى ${about}`, `${who} arrived at ${about}`];
    // The server doesn't know the reader's time zone, so the time is left out.
    case 'meet': return [`${who}: نتقابل في ${place}`, `${who}: let’s meet at ${place}`];
    case 'meet_off': return [`إلغاء اللقاء في ${about}`, `The meeting at ${about} is cancelled`];
    case 'role_deputy': return [`${about}: الدور صار نائب المشرف`, `${about} is now a deputy`];
    case 'role_member': return [`${about}: الدور صار عضو`, `${about} is now a member`];
    case 'role_child': return [`${about}: الدور صار طفل`, `${about} is now in child mode`];
    case 'rights': return [`تعديل صلاحيات ${about}`, `What ${about} can do was changed`];
    case 'place_new': return [`${who}: مكان جديد «${about}»`, `${who} added the place “${about}”`];
    case 'place_changed': return [`${who}: تعديل مكان «${about}»`, `${who} changed the place “${about}”`];
    case 'place_gone': return [`${who}: حذف مكان «${about}»`, `${who} deleted the place “${about}”`];
    case 'late': return [
      `${who} ما وصل ${place}. كان المفروض قبل ${time}`,
      `${who} isn’t at ${place} yet. Expected by ${time}`,
    ];
    case 'late_unknown': return [
      `ما نعرف إذا ${who} وصل ${place} قبل ${time}. موقعه ما يوصلنا`,
      `We can’t tell whether ${who} reached ${place} by ${time}. Their location isn’t coming through`,
    ];
    case 'speed': return [`سرعة ${who} وصلت ${about} كم/س`, `${who} is driving at ${about} km/h`];
  }
  return null;
}

/** Null for what isn't worth an alert. */
export function words(n: Note, english: boolean) {
  const pick = (both: [string, string]) => both[english ? 1 : 0];
  const app = pick(['سربنا', 'Sirbna']);
  const from = n.private ? pick([`${n.name} (خاص)`, `${n.name} (private)`]) : n.name;
  const say = (title: string, body: string, tag: string, urgent = false) =>
    ({ title, body, tag, urgent });
  switch (n.kind) {
    case 'sos': return say(
      pick([`فزعة! ${n.name} بحاجتكم`, `SOS from ${n.name}`]),
      pick(['اتصلوا الحين. لو فيه خطر، اتصلوا بالطوارئ.', 'Call now. If there is danger, call emergency services.']),
      'sos', true,
    );
    case 'call': return say(
      pick([`مكالمة من ${n.name}`, `Call from ${n.name}`]),
      pick(['اضغط عشان ترد', 'Tap to answer']), 'call', true,
    );
    case 'missed': return say(pick([`مكالمة فائتة من ${n.name}`, `Missed call from ${n.name}`]), app, 'call');
    case 'event': return say(
      n.type === 'arrived'
        ? pick([`${n.name}: وصول إلى ${n.place}`, `${n.name} arrived at ${n.place}`])
        : pick([`${n.name}: خروج من ${n.place}`, `${n.name} left ${n.place}`]),
      app, 'place',
    );
    case 'ask': return say(n.name, pick(['وينكم؟', 'Where are you?']), 'ask', true);
    case 'location': return say(from, n.body || pick(['مكان وقت الإرسال', 'Location when sent']), 'chat');
    case 'system': {
      const line = system(n);
      return line && say(app, pick(line), n.body === 'late' || n.body === 'late_unknown' ? 'late' : 'chat');
    }
  }
  if (!n.body) return null;
  const known = quick[n.body];
  return say(from, known ? pick(known) : n.body, 'chat');
}
