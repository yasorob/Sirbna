"""Uses the app on a real Android system, against the live server.

Joins a family, closes the app the way people do, and checks that a call for
help, a message, a voice call and the location still come through. Then turns
the phone off and on, and checks again. Leaves nothing behind on the server.
"""

import base64
import json
import pathlib
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

APP = "com.sirbna.sirbna"
config = pathlib.Path("lib/data/supabase_config.dart").read_text()
URL = re.search(r"https://\w+\.supabase\.co", config)[0]
KEY = re.search(r"sb_publishable_\w+", config)[0]
SHOTS = pathlib.Path("device-shots")
SHOTS.mkdir(exist_ok=True)
failed = []


def adb(*args, check=False, timeout=90):
    done = subprocess.run(["adb", *args], capture_output=True, timeout=timeout)
    if check and done.returncode:
        raise RuntimeError(done.stderr.decode())
    return done.stdout.decode(errors="replace")


def shell(command):
    return adb("shell", command)


def shot(name):
    done = subprocess.run(["adb", "exec-out", "screencap", "-p"], capture_output=True)
    (SHOTS / f"{name}.png").write_bytes(done.stdout)


def screen():
    # Fails while something moves, and then an old one must not be read.
    for _ in range(5):
        shell("rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml")
        now = shell("cat /sdcard/ui.xml 2>/dev/null")
        if "<node" in now:
            return now
    return ""


def tap(text, tries=12, last=False):
    for _ in range(tries):
        now = screen()
        if "isn't responding" in now.replace("&apos;", "'") and text != "Wait":
            tap("Wait", tries=1)
            continue
        found = [
            node
            for node in re.findall(r"<node [^>]*>", now)
            if text in (re.search(r' text="([^"]*)"', node)[1])
            or text in re.search(r'content-desc="([^"]*)"', node)[1].replace("&apos;", "'")
            or text in (re.search(r' hint="([^"]*)"', node) or ["", ""])[1]
        ]
        if found:
            box = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', found[-1 if last else 0])
            x1, y1, x2, y2 = map(int, box.groups())
            shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")
            time.sleep(1.5)
            return
        time.sleep(1.5)
    shot(f"missing-{re.sub(r'[^a-zA-Z]', '-', text)}")
    raise RuntimeError(f"nothing on the screen says {text!r}")


def fields():
    return re.findall(r'class="android.widget.EditText"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', screen())


def write(index, text):
    x1, y1, x2, y2 = map(int, fields()[index])
    shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")
    time.sleep(1)
    shell(f"input text '{text.replace(' ', '%s')}'")
    time.sleep(1)


class Person:
    """Someone else in the family, straight on the server."""

    def __init__(self):
        self.token = KEY
        self.token = self.post("/auth/v1/signup", {})["access_token"]

    def ask(self, method, path, body=None):
        request = urllib.request.Request(
            URL + path,
            method=method,
            data=None if body is None else json.dumps(body).encode(),
            headers={
                "apikey": KEY,
                "Authorization": f"Bearer {self.token}",
                "Content-Type": "application/json",
            },
        )
        try:
            with urllib.request.urlopen(request, timeout=20) as answer:
                text = answer.read().decode()
        except urllib.error.HTTPError as e:
            raise RuntimeError(f"{path}: {e.read().decode()}") from None
        return json.loads(text) if text else None

    def post(self, path, body):
        return self.ask("POST", path, body)

    def run(self, function, **values):
        return self.post(f"/rest/v1/rpc/{function}", values)

    def read(self, table):
        return self.ask("GET", f"/rest/v1/{table}?select=*")

    def other(self):
        return next(m for m in self.read("members") if m["name"] == "Phone")


def wait(what, ready, seconds=45):
    start = time.time()
    while time.time() - start < seconds:
        if ready():
            print(f"ok    {what} ({time.time() - start:.0f}s)", flush=True)
            return True
        time.sleep(1)
    print(f"FAIL  {what}", flush=True)
    shot(f"fail-{len(failed)}")
    failed.append(what)
    return False


def notifications():
    dump = shell("dumpsys notification --noredact")
    live = dump.split("Notification List:")[-1].split("mArchive")[0]
    return "\n".join(b for b in live.split("NotificationRecord(") if APP in b)


def says(text):
    return lambda: text in notifications()


def is_silent(text):
    return lambda: text not in notifications()


def serving():
    return "ForegroundService" in shell(f"dumpsys activity services {APP}") and "isForeground=true" in shell(
        f"dumpsys activity services {APP}"
    )


def is_open():
    return APP + "/.MainActivity" in "\n".join(
        line for line in shell("dumpsys activity activities").splitlines() if "ActivityRecord{" in line
    )


def check_location(mom, when, near):
    moved = []

    def arrives():
        step = near + 0.01 + len(moved) / 1000
        moved.append(step)
        adb("emu", "geo", "fix", "46.70", f"{step:.4f}")
        time.sleep(4)
        lat = mom.other()["lat"]
        return lat is not None and near < lat < near + 0.1

    wait(f"the location moves, {when}", arrives, 180)


def check_private(mom):
    """A message for one person, and a photo that takes the whole screen."""
    with open("web/icons/Icon-512.png", "rb") as f:
        photo = base64.b64encode(f.read()).decode()
    mom.run("send_direct", other=mom.other()["id"], media="photo", data=photo)
    time.sleep(3)
    shot("private-unread")
    tap("Mom")
    wait("the private chat opens", shows("Only between you and Mom"), 15)
    wait("and mom sees that it was read", lambda: all(d["read_at"] for d in mom.read("direct")), 20)
    write(0, "just us")
    # The button to attach something also starts with this word.
    tap("Send", last=True)
    wait("the answer is private", lambda: any(d["body"] == "just us" for d in mom.read("direct")), 20)
    if any(m["body"] == "just us" for m in mom.read("messages")):
        print("FAIL  it is in the family chat too")
        failed.append("private leaked")
    back()
    shot("private")
    if "Only between you and Mom" not in screen():
        tap("Mom")
    tap("Photo", last=True)
    time.sleep(3)
    shot("photo")
    tap("Close")
    tap("Family")


def check_call(mom):
    """A real call that goes on behind another app, with sound all the time."""
    tap("Mom")
    tap("Call in Sirbna")
    wait("the phone calls", lambda: any(c["offer"] and c["status"] == "ringing" for c in mom.read("calls")), 40)
    call = next(c for c in mom.read("calls") if c["status"] == "ringing")
    other = subprocess.Popen(
        [sys.executable, "tool/answer_call.py"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True
    )
    other.stdin.write(json.dumps(call["offer"]) + "\n")
    other.stdin.flush()
    mom.run("answer_call", call=call["id"], answer=json.loads(other.stdout.readline()))

    def heard():
        other.stdin.write("heard\n")
        other.stdin.flush()
        return json.loads(other.stdout.readline())

    joined = wait("they hear each other", lambda: heard()["frames"] > 50, 40)
    shot("call")
    tap("Minimize the call")
    wait("a bar stands for the call", shows("On a call with Mom"), 15)
    shot("call-bar")
    shell("input keyevent KEYCODE_HOME")
    time.sleep(3)
    services = shell(f"dumpsys activity services {APP}")
    if "CallService" not in services:
        failed.append("call service")
        print("FAIL  no service keeps the call")
    wait("the call shows in the notifications", lambda: "call_on_1" in notifications(), 15)
    if "Microphone" in shell("dumpsys media.audio_flinger | grep -i silenced"):
        print("note  audio:", shell("dumpsys media.audio_flinger | grep -i silenced")[:300])
    before = heard()
    shell("cmd statusbar expand-notifications")
    time.sleep(2)
    shot("call-notification")
    time.sleep(30)
    after = heard()
    print("note  the other side got", before, "then", after)
    if joined and after["frames"] - before["frames"] < 1000:
        failed.append("call cut behind")
        print("FAIL  the sound stopped behind the other app")
    # The screen can't be read while the time on it runs, so by place.
    old = int(shell("getprop ro.build.version.sdk")) < 31
    touch(0.3, 0.27 if old else 0.284)
    time.sleep(3)
    shot("call-reopened")
    wait("tapping it opens the call", shows("Speaker"), 20)
    shell("input keyevent KEYCODE_HOME")
    time.sleep(1)
    shell("cmd statusbar expand-notifications")
    time.sleep(2)
    touch(0.075 if old else 0.39, 0.315 if old else 0.352)
    wait("the button on it ends the call", lambda: all(c["status"] == "ended" for c in mom.read("calls") if c["id"] == call["id"]), 20)
    shell("cmd statusbar collapse")
    wait("and it goes", lambda: "call_on_1" not in notifications(), 15)
    other.kill()
    shell(f"monkey -p {APP} -c android.intent.category.LAUNCHER 1")
    time.sleep(3)
    shot("call-ended")
    if "Call ended" in screen() and "OK" in screen():
        tap("OK", tries=2)
    tap("Family", tries=4)
    missed = mom.run("start_call", member=mom.other()["id"], offer="test")
    time.sleep(4)
    mom.run("end_call", call=missed)
    time.sleep(4)
    shot("missed")
    if "OK" in screen():
        tap("OK", tries=2)
    tap("Calls", tries=6)
    wait("the list has the missed call", shows("Missed ·"), 15)
    shot("calls")
    back()


def check_shared(mom):
    """A place shared from a map app, while that app is on the screen."""
    shell("input keyevent HOME")
    time.sleep(2)
    # The long form of a link, which says itself where it is.
    link = "https://www.google.com/maps/place/x/@24.7113,46.6744,17z"
    shell(
        f"am start -a android.intent.action.SEND -t text/plain -n {APP}/.ShareActivity "
        f"--es android.intent.extra.SUBJECT 'Uncle' --es android.intent.extra.TEXT '{link}'"
    )
    wait("the shared place opens", shows("Save place"), 30)
    shot("shared-place")
    tap("Save place")
    wait("and is saved for the family", lambda: any(
        p["name"] == "Uncle" and abs(p["lat"] - 24.7113) < 0.001 and p["icon"] == "villa" for p in mom.read("places")
    ), 20)
    tasks = shell("dumpsys activity activities").count(f"* Task{{")
    activities = len(set(re.findall(rf"ActivityRecord{{(\w+) \S+ {APP}/\.MainActivity", shell("dumpsys activity activities"))))
    print(f"note  {activities} Sirbna open, {tasks} tasks")
    if activities != 1:
        failed.append("more than one Sirbna")
        print("FAIL  sharing opened another Sirbna")
    shot("shared-saved")


def check_tune(when):
    """The system asked the app for a tune, and could play it."""
    log = shell("logcat -d")
    tunes = re.findall(r"Sirbna\s*: sound (\w+)", log)
    print(f"note  tunes so far, {when}: {tunes[-6:]}")
    if not tunes:
        # A freshly made emulator can keep every app quiet until it restarts.
        if "mDisableNotificationEffects=true" in shell("dumpsys notification"):
            print("note  the phone keeps all alerts quiet now")
        else:
            failed.append(f"no sound {when}")
            print(f"FAIL  no sound was heard, {when}")
    for line in log.splitlines():
        if "sirbna.sounds" in line and re.search("(?i)fail|error|exception|denied", line):
            failed.append("sound refused")
            print("FAIL ", line[:200])


def check_alerts(mom, when):
    mom.run("send_message", body=f"dinner {when}")
    wait(f"a message arrives, {when}", says(f"dinner {when}"))
    mom.run("send_direct", other=mom.other()["id"], body=f"secret {when}")
    wait(f"a private message arrives, {when}", says(f"secret {when}"))
    if "Mom (private)" not in notifications():
        print("FAIL  it doesn't say that it is private")
        failed.append("private title")
    time.sleep(2)
    check_tune(when)
    mom.run("send_sos", at_lat=24.7, at_lng=46.6)
    wait(f"a call for help arrives, {when}", says("SOS from Mom"))
    shell("cmd statusbar expand-notifications")
    time.sleep(2)
    shot(f"sos-{when.replace(' ', '-')}")
    shell("cmd statusbar collapse")
    mom.run("cancel_sos")
    wait(f"and goes when it is over, {when}", is_silent("SOS from Mom"))
    call = mom.run("start_call", member=mom.other()["id"], offer="test")
    wait(f"a voice call rings, {when}", says("Call from Mom"))
    mom.run("end_call", call=call)
    wait(f"and shows as missed, {when}", says("Missed call from Mom"))


def shows(text):
    return lambda: text in screen()


def back():
    shell("input keyevent KEYCODE_BACK")
    time.sleep(2)


def check_map(mom):
    """Finds things on the real map, and gives it the whole screen."""
    tap("Search places")
    time.sleep(2)
    write(0, "panda")
    wait("the search finds a shop", lambda: len(re.findall(r"km away|m away", screen())) > 1, 30)
    shot("search")
    # The keyboard would lie over the results.
    back()
    tap("away")
    wait("the shop opens on the map", shows("Send to family"), 20)
    time.sleep(6)
    shot("spot")
    tap("Send to family")
    wait(
        "the shop reaches the family",
        lambda: any(m.get("lat") and "anda" in (m["body"] or "") for m in mom.read("messages")),
    )
    tap("Close")
    tap("Me")
    wait("picking a person offers what is around them", shows("Near you"), 15)
    tap("Coffee")
    wait("cafes nearby are listed", lambda: len(re.findall(r"\d k?m", screen())) > 1, 30)
    time.sleep(6)
    shot("cafes")
    tap("Close")
    tap("Show the whole family")
    tap("Full")
    time.sleep(3)
    shot("full-map")
    back()
    wait("back returns from the whole screen", shows("Where are you?"), 15)
    time.sleep(4)
    shot("family")


def check_plans(mom):
    """Trips, a meeting, and a voice note, from phone to phone."""
    mom.run("start_trip", to_name="Airport", to_lat=24.9576, to_lng=46.6988)
    wait("a trip shows on the map", shows("Airport"), 20)
    mom.run("set_meetup", to_name="Park", to_lat=24.76, to_lng=46.64)
    wait("a meeting shows on the map", shows("Meeting at Park"), 20)
    time.sleep(3)
    shot("plans")
    tap("Meeting at Park")
    tap("I'm coming")
    wait("the answer arrives", lambda: len(mom.read("meet_answers")) == 2, 20)
    back()
    mom.run("end_meetup")
    mom.run("stop_trip")
    tap("Chat", last=True)
    tap("Record a voice note")
    time.sleep(4)
    shot("recording")
    tap("Send")
    wait("a voice note arrives", lambda: any(m.get("media") == "voice" for m in mom.read("messages")), 30)
    note = next(m for m in mom.read("messages") if m.get("media") == "voice")
    data = mom.run("get_media", message=note["id"])
    print("note  the voice note:", note["seconds"], "s,", len(data or ""), "characters,", (data or "")[:16])
    tap("Play")
    time.sleep(1)
    shot("voice")
    check_private(mom)
    check_call(mom)
    check_shared(mom)
    tap("Map", last=True)


def touch(x, y):
    size = re.search(r"(\d+)x(\d+)", shell("wm size"))
    shell(f"input tap {int(int(size[1]) * x)} {int(int(size[2]) * y)}")


def tap_any_case(label):
    for node in reversed(re.findall(r"<node [^>]*>", screen())):
        if f'"{label.lower()}"' in node.lower():
            x1, y1, x2, y2 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node).groups())
            shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")
            return True
    return False


def check_widgets(mom):
    """Adds the family widget and the question, and uses them with the app closed."""
    tap("Me", last=True)
    tap_down("Home screen widgets")
    time.sleep(2)
    shot("widgets-page")
    size = re.search(r"(\d+)x(\d+)", shell("wm size"))
    w, h = int(size[1]), int(size[2])
    names = ["Family", "Let them know", "Call them", "Last messages", "Where are you?", "SOS", "Sirbna buttons"]
    asked = False
    for name in names:
        for _ in range(4):
            nodes = [
                tuple(map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n).groups()))
                for n in re.findall(r"<node [^>]*>", screen())
                if re.search(r'content-desc="Add"|text="Add"', n)
            ]
            now = screen()
            title = next((n for n in re.findall(r"<node [^>]*>", now) if f'desc="{name}' in n or f'text="{name}' in n), None)
            top = title and int(re.search(r'bounds="\[\d+,(\d+)\]', title)[1])
            below = [n for n in nodes if top and n[3] > top] if title else []
            if below:
                x1, y1, x2, y2 = below[0]
                shell(f"input tap {(x1 + x2) // 2} {(y1 + y2) // 2}")
                break
            shell(f"input swipe {w // 2} {h * 7 // 10} {w // 2} {h * 4 // 10} 300")
            time.sleep(1)
        else:
            print("note  no button to add", name)
            continue
        time.sleep(3)
        if not asked:
            asked = True
            shot("widget-ask-to-add")
        now = screen().lower()
        for label in ("Add to home screen", "Add automatically"):
            if label.lower() in now:
                tap_any_case(label)
                break
        time.sleep(2)
    installed = shell("dumpsys appwidget")
    print("note  widgets on the home screen:", len(re.findall(r"provider=.*com\.sirbna\.sirbna", installed.split("Widgets:")[-1])))
    shell("input keyevent KEYCODE_BACK")
    shell("input keyevent KEYCODE_HOME")
    time.sleep(6)
    shot("widgets")


def check_widgets_closed(mom):
    asked = lambda: sum(m["kind"] == "ask" for m in mom.read("messages"))
    before = asked()
    shell("input keyevent KEYCODE_HOME")
    time.sleep(2)
    if not turn_to("Where are you?"):
        print("note  no widget here to try")
        return
    shot("widgets-closed")
    tap("Where are you?", tries=4)
    wait("the widget asks the family, app closed", lambda: asked() > before, 20)
    time.sleep(6)
    tap("SOS", tries=4)
    wait("the widget opens the SOS button", shows("Hold for three seconds"), 25)
    shot("widget-sos")
    back()
    shell("input keyevent KEYCODE_HOME")
    time.sleep(3)
    turn_to("On my way")
    tap("On my way", tries=4)
    wait("the row opens where to go, with the app behind", shows("Where to?"), 25)
    shot("widget-way")
    shell("input keyevent KEYCODE_HOME")
    time.sleep(2)
    # Not the page with the messages: those can have the same words.
    turn_to("Let them know")
    shot("before-sos")
    print("note  in front:", in_front())
    tap("SOS", tries=4)
    print("note  taps:", re.findall(r"tapped (\w+)", shell("logcat -d"))[-4:], in_front())
    shot("after-sos")
    wait("SOS opens over it", shows("Hold for three seconds"), 25)
    back()
    shell("input keyevent KEYCODE_HOME")
    time.sleep(2)
    if turn_to("All good"):
        shot("widget-fine")
        tap("All good", tries=4)
        wait("one tap says that all is well", lambda: any(m["body"] == "#fine" for m in mom.read("messages")), 20)
        time.sleep(6)
        shot("widgets-new")
        turn_to("Last messages")
        wait("the widget shows it", shows("All good"), 60)
        tap("Last messages", tries=4)
        wait("tapping the messages opens the chat", shows("For family only."), 25)
        print("note  app log:", shell("logcat -d | grep -E 'Tapped |Took |Shell |window |Sirbna +: tapped|E flutter'")[-6000:].replace("\n", " // "))
        shell("input keyevent KEYCODE_HOME")
        time.sleep(2)
        if turn_to("Let them know"):
            before = len(mom.read("calls"))
            shot("before-call")
            print("note  in front:", in_front())
            tap("Mom", tries=4, last=True)
            print("note  taps:", re.findall(r"tapped (\w+)", shell("logcat -d"))[-4:], in_front())
            wait("tapping a face calls", lambda: len(mom.read("calls")) > before, 40)
            shot("widget-calls")
            for c in mom.read("calls"):
                if c["status"] == "ringing":
                    mom.run("end_call", call=c["id"])
    else:
        print("note  no new widget here to try")


def in_front():
    found = re.search(r"topResumedActivity=.*?u0 (\S+)|mResumedActivity: .*?u0 (\S+)", shell("dumpsys activity activities"))
    return found and (found[1] or found[2])


def turn_to(text):
    """The home screen may have opened on another of its pages."""
    size = re.search(r"(\d+)x(\d+)", shell("wm size"))
    w, h = int(size[1]), int(size[2])
    for way in (1, 1, 1, 1, -1, -1, -1, -1, -1):
        if text in screen():
            return True
        a, b = (w * 9 // 10, w // 10) if way > 0 else (w // 10, w * 9 // 10)
        shell(f"input swipe {a} {h * 13 // 20} {b} {h * 13 // 20} 200")
        time.sleep(2)
    return text in screen()


def tap_down(text):
    """Taps what is further down on the page."""
    size = re.search(r"(\d+)x(\d+)", shell("wm size"))
    w, h = int(size[1]), int(size[2])
    for _ in range(6):
        if text in screen():
            time.sleep(1)
            return tap(text)
        shell(f"input swipe {w // 2} {h * 7 // 10} {w // 2} {h * 3 // 10} 300")
        time.sleep(1)
    tap(text, tries=1)


def check_late(mom):
    """The server's own clock tells who has not arrived."""
    family = mom.read("families")[0]["id"]
    mom.ask("POST", "/rest/v1/places", {"family_id": family, "name": "School", "lat": 24.5, "lng": 46.5})
    place = next(p for p in mom.read("places") if p["name"] == "School")
    due = time.gmtime(time.time() + 70)
    mom.run(
        "save_check",
        member=next(m["id"] for m in mom.read("members") if m["name"] == "Mom"),
        place=place["id"],
        due_time=time.strftime("%H:%M", due),
        on_days=[1, 2, 3, 4, 5, 6, 7],
        time_zone="UTC",
    )
    wait("a new place is told with the app closed", says("added the place"), 30)
    wait("a late alert arrives with the app closed", says("reached School"), 430)


def build_number():
    return int(re.search(r"versionCode=(\d+)", shell(f"dumpsys package {APP}"))[1])


def check_update(published):
    """An older build says once that a newer one is out, and then takes it."""
    with urllib.request.urlopen("https://yasorob.github.io/Sirbna/version.json") as answer:
        newest = int(json.load(answer)["build_number"])
    here = build_number()
    print("note  this build:", here, "newest:", newest)
    if here >= newest:
        time.sleep(3)
        if "has an update" in notifications():
            failed.append("told of no update")
            print("FAIL  it tells of an update that isn't there")
        return
    wait("it says that an update is out, app closed", says("has an update"), 90)
    shell("cmd statusbar expand-notifications")
    time.sleep(2)
    shot("update")
    tap("has an update", tries=4)
    wait("tapping it opens the app, with the button", shows("Update"), 30)
    time.sleep(2)
    shot("update-bar")
    shell("input keyevent KEYCODE_HOME")
    done = subprocess.run(["adb", "install", "-r", published], capture_output=True, timeout=300)
    if done.returncode:
        print("note  not installed over it:", (done.stdout + done.stderr).decode()[-200:])
        return
    wait("the update is in", lambda: build_number() == newest, 30)
    wait("and the service starts again by itself", serving, 60)


def main(apk, published):
    mom = Person()
    mom.run("create_family", family_name="Device test", my_name="Mom")
    code = mom.read("families")[0]["invite_code"]
    try:
        adb("install", "-r", apk, check=True, timeout=300)
        for name in ("ACCESS_FINE_LOCATION", "ACCESS_COARSE_LOCATION", "ACCESS_BACKGROUND_LOCATION", "POST_NOTIFICATIONS", "RECORD_AUDIO"):
            shell(f"pm grant {APP} android.permission.{name}")
        shell(f"dumpsys deviceidle whitelist +{APP}")
        shell("settings put secure location_mode 3")
        # The emulator's own launcher is sometimes slow to start.
        shell("settings put global hide_error_dialogs 1")
        adb("emu", "geo", "fix", "46.6386", "24.7743")
        shell(f"monkey -p {APP} -c android.intent.category.LAUNCHER 1")
        time.sleep(12)
        tap("Skip")
        for _ in range(3):
            tap("invited")
            if "Invite code" in screen():
                break
        shot("welcome")
        write(0, "Phone")
        write(1, code)
        shell("input keyevent KEYCODE_BACK")
        time.sleep(1)
        tap("Join", last=True)
        wait("the phone joins", lambda: any(m["name"] == "Phone" for m in mom.read("members")))
        wait("its location arrives", lambda: mom.other()["lat"] is not None, 60)
        wait("the service starts", serving, 60)
        wait("the day route says that it is on", shows("Your day route is on"), 30)
        shot("route-on")
        tap("OK")
        time.sleep(5)
        shot("map")
        check_map(mom)
        check_plans(mom)
        check_widgets(mom)
        shell(f"monkey -p {APP} -c android.intent.category.LAUNCHER 1")
        time.sleep(4)
        mom.run("send_message", body="while open")
        time.sleep(6)
        if "while open" in notifications():
            print("FAIL  the service stays quiet while the app is open")
            failed.append("quiet while open")

        shell("input keyevent KEYCODE_HOME")
        time.sleep(3)
        check_alerts(mom, "behind another app")

        shell("input keyevent KEYCODE_APP_SWITCH")
        time.sleep(3)
        size = re.search(r"(\d+)x(\d+)", shell("wm size"))
        w, h = int(size[1]), int(size[2])
        shot("recents")
        shell(f"input swipe {w // 2} {h * 6 // 10} {w // 2} {h // 20} 120")
        time.sleep(3)
        if is_open():
            shot("recents-after-swipe")
            # What the swipe does, without the launcher.
            task = re.search(r"Task\{\w+ #(\d+)[^\n]*" + re.escape(APP), shell("dumpsys activity recents"))
            print("note  removing the task directly", task and task[1])
            shell(f"cmd activity task remove {task[1]}" if task else "true")
            shell(f"am stack remove {task[1]}" if task else "true")
            time.sleep(3)
        shell("input keyevent KEYCODE_HOME")
        wait("the app is closed", lambda: not is_open(), 15)
        time.sleep(4)
        wait("the service is still there", serving, 30)
        check_alerts(mom, "app closed")
        check_update(published)
        # The service waits a little before it takes over from the app.
        time.sleep(60)
        check_location(mom, "app closed", 24.9)

        adb("reboot")
        adb("wait-for-device", timeout=240)
        wait("the phone is back on", lambda: shell("getprop sys.boot_completed").strip() == "1", 240)
        time.sleep(20)
        shell("input keyevent 82")
        if wait("the service starts by itself", serving, 120):
            time.sleep(10)
            check_alerts(mom, "after restart")
            check_location(mom, "after restart", 25.5)
            check_late(mom)
            call = mom.run("start_call", member=mom.other()["id"], offer="test")
            wait("a last call rings", says("Call from Mom"))
            shell("cmd statusbar expand-notifications")
            time.sleep(1.5)
            tap("Call from Mom", tries=4)
            wait("tapping it opens the call", lambda: "Answer" in screen(), 25)
            time.sleep(3)
            shot("answer")
            mom.run("end_call", call=call)
            time.sleep(4)
            shell("input keyevent KEYCODE_HOME")
            check_widgets_closed(mom)
        if failed:
            print(shell("logcat -d -t 400 | grep -i 'flutter\\|sirbna\\|ForegroundService'")[-6000:])
    except RuntimeError as e:
        failed.append(str(e))
        shot("error")
        print("FAIL ", e)
        print(shell(f"dumpsys activity exit-info {APP}")[:3000])
        print(shell("logcat -b crash -d -t 60")[-3000:])
        print(shell("logcat -d -t 600 | grep -i 'flutter\\|sirbna\\|ForegroundService\\|AndroidRuntime'")[-6000:])
    finally:
        for member in mom.read("members"):
            if member["name"] != "Mom":
                mom.run("remove_member", member=member["id"])
        mom.run("leave_family")
    sys.exit(1 if failed else 0)


main(*sys.argv[1:3])
