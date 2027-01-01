<div align="center">

<a href="https://yasorob.github.io/Sirbna/home/en/"><img src="brand/readme/banner.webp" width="100%" alt="A flock of birds gathers into a map pin, and a gold bird cuts through it to reveal the Sirbna logo"></a>

# Many paths, one flock

**Your whole family on one map. Free, no ads, and everyone shares by choice.**

[**Website**](https://yasorob.github.io/Sirbna/home/en/) &nbsp;·&nbsp; [**Download for Android**](https://github.com/yasorob/Sirbna/releases/download/preview/sirbna.apk) &nbsp;·&nbsp; [**Try it in your browser**](https://yasorob.github.io/Sirbna/) &nbsp;·&nbsp; [**العربية**](README.md)

<br>

<img src="brand/readme/en-map.webp" width="23%" alt="The map: where everyone is, and the Where are you? button"> <img src="brand/readme/en-arrival.webp" width="23%" alt="An alert: Sara arrived home"> <img src="brand/readme/en-chat.webp" width="23%" alt="Family chat"> <img src="brand/readme/en-places.webp" width="23%" alt="Saved places and their alerts">

</div>

<br>

## Why Sirbna?

*Sirb* is Arabic for a flock of birds. *Sirbna* is **our flock**.

A bird leaves on its own path and comes back by choice. So does a family: one at work, one at school, one on the road, and everyone wondering the same thing. **Did you get there?**

Sirbna answers before you ask. Our promise is three words: **care, not control.**

## What it does

| | |
|:--|:--|
| **Map** | Where everyone is, live, with battery level and time of last update |
| **Where are you?** | One question reaches everyone, and they answer with one tap |
| **Arrivals** | Save home, school and work, and hear the moment someone arrives or leaves |
| **On my way** | They see where you are going and about how long is left, and hear when you arrive |
| **Meet up** | A place and a time, and everyone says whether they are coming |
| **If someone doesn’t arrive** | “If Sara isn’t at school by 7:30, tell us” |
| **Day route** | The way, the stops with their addresses, and the top speed. On from the start, anyone can stop it for themselves, and it is erased after 30 days |
| **Chat** | Family only: photos, voice notes, replies, reactions, and who has seen it |
| **Private chat** | Between two people in the family. In the app nobody else sees it, not even an admin. Not end-to-end encrypted |
| **Calls** | Voice, phone to phone. They go on behind other apps, with a list of missed ones |
| **Search** | Food, pharmacies, mosques and fuel nearby, sent to the family in one tap |
| **SOS** | Hold for three seconds to send your location and ask for help, and cancel if you are fine |
| **Roles** | Admin, deputy, member and child, and an admin can change what each person may do |
| **Widgets** | Family, Where are you?, SOS, a quick “All good”, call a face, and the last messages (Android) |
| **History** | Who arrived, who left and when, for the last 30 days |
| **Your look** | A photo or an icon and a colour for each person, day and night, Arabic and English |
| **Return code** | New phone? Come back with the same name and history |

<div align="center">
<br>
<img src="brand/readme/en-search.webp" width="23%" alt="Searching for places nearby"> <img src="brand/readme/en-look.webp" width="23%" alt="Everyone picks a name, colour and icon"> <img src="brand/readme/en-history.webp" width="23%" alt="Arrivals and departures"> <img src="brand/readme/en-sos.webp" width="23%" alt="The SOS button">
<br><br>
</div>

## Your privacy is yours

- **By choice:** don’t want to share? Turn off location on your phone.
- **Everyone knows their rights:** an admin sets them, and the family hears when they change.
- **No ads, and your data is never sold.**
- **We forget quickly:** day routes, places, photos and voice notes are erased after 30 days, messages after 180.
- **Family only:** nobody joins without an invite code from you.

## Try it

1. [Download the Android build](https://github.com/yasorob/Sirbna/releases/download/preview/sirbna.apk) (about 100 MB), or [open it in the browser](https://yasorob.github.io/Sirbna/) on an iPhone.
2. Choose **New family** and enter your name.
3. Send the invite code, and your family appears on your map.

> [!IMPORTANT]
> This is a test version. On Android, alerts arrive even when the app is closed. On an iPhone, add it to your Home Screen from Safari and allow notifications; your own location updates only while it is open. Everything needs internet on both sides, so never rely on SOS alone in danger: **call emergency services first.**

## The brand

<a href="brand/"><img src="brand/readme/brand.webp" width="100%" alt="Pages from the Sirbna brand book"></a>

A map pin, cut by a bird. Everything else comes from that bird: the pattern, the motion, even the progress steps inside the app.

| Turquoise | Navy | Breeze | Light turquoise | Sunset gold |
|:-:|:-:|:-:|:-:|:-:|
| ![](brand/readme/c-0A8F86.png) | ![](brand/readme/c-12304A.png) | ![](brand/readme/c-DDF0EE.png) | ![](brand/readme/c-3CC9BC.png) | ![](brand/readme/c-F2A93B.png) |
| `#0A8F86` | `#12304A` | `#DDF0EE` | `#3CC9BC` | `#F2A93B` |
| Core | Text and night | Grounds | On navy | **Arrival only** |

The logo, icon, pattern and colours are ready to use in [`brand`](brand/).

## Under the hood

```mermaid
flowchart LR
  A["Sirbna app<br/>Flutter: Android, web"] <-->|"family, places, chat"| S[("Supabase<br/>Postgres + row rules")]
  A <-->|"voice, phone to phone"| B["Another phone"]
  A -->|"map tiles"| M["OpenFreeMap<br/>OpenStreetMap"]
  C["GitHub Actions"] -->|"APK + web build"| A
```

| Where | What |
|:--|:--|
| [`app-foundation`](https://github.com/yasorob/Sirbna/tree/app-foundation) branch | The app, with how to build and run it |
| [`docs`](docs/) | The website, Arabic and English |
| [`brand`](brand/) | Logo, icon, pattern and colours |

<div align="center">
<br>
<img src="brand/logo/sirbna-pin.svg" width="44" alt="">
<br><br>
<b>Everyone is home.</b>
<br><br>
<sub>Alexandria font, OFL. Map data © OpenStreetMap contributors.</sub>
</div>
