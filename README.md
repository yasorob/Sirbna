<div dir="rtl">

# سربنا | Sirbna

كلٌّ في دربه، وسربنا واحد.

سربنا تطبيق للعائلة، يجمعكم على خريطة وحدة عشان تعرفون وين كل واحد وتتطمّنون عليه، بدون مكالمات «وينك؟» كل شوي. مجاني للكل.

## وش فيه

- مواقع العائلة مباشرة، والتطبيق مفتوح أو على تطبيق ثاني
- محادثة للعائلة: ردود، وتفاعلات، وإرسال المكان، ومن شاف الرسالة
- مكالمات صوتية من جوال لجوال، واتصال عادي أو واتساب بضغطة
- زر «وينكم؟» وردود جاهزة
- أماكن بلا حد، لكل مكان رمزه ولونه وتنبيهاته
- زر النجدة، مع إلغاء
- سجل آخر 30 يوم
- رمز رجوع: ترجع لعائلتك بنفس اسمك وسجلك لو حذفت التطبيق أو غيّرت جوالك
- مشرف ونائب وعضو وطفل، وصلاحيات لكل واحد
- عربي وإنجليزي، ونهاري وليلي

النسخة الحالية 0.4 تجريبية. الناقص: الإشعارات والتطبيق مسكّر. لين تجهز، التنبيهات توصل بس للي التطبيق شغّال عنده.

السيرفر وقوانين الخصوصية في مجلد `supabase`.

</div>

## Building

Every push builds the Android app and a web version with GitHub Actions. To run it yourself:

```bash
flutter create --org com.sirbna --project-name sirbna --platforms android,web .
python3 tool/prepare_android.py
flutter pub get
flutter run
```

Every word the app shows is in `lib/l10n/strings.dart`, in Arabic and English.

Calls connect phone to phone with public STUN servers. Some mobile networks block that. To support them, add a TURN server to `private.settings` in the database. The app picks it up without a new version.

The Alexandria font is under the OFL license. Maps are from OpenFreeMap and OpenMapTiles, with OpenStreetMap data. The sounds were made for this app.
