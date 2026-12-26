from pathlib import Path

import lupa.lua51 as lupa
import pytest

ROOT = Path(__file__).parent


def load(before=""):
    lua = lupa.LuaRuntime()
    lua.execute(before)
    lua.execute((ROOT / "stub.lua").read_text(encoding="utf-8"))
    # The files the TOC lists, sharing one table as the client does.
    run = lua.eval('function(source, name) assert(loadstring(source, name))("Kodometer", NS) end')
    lua.execute("NS = {}")
    addon = ROOT.parent / "Kodometer"
    for line in (addon / "Kodometer.toc").read_text(encoding="utf-8").splitlines():
        if line.endswith(".lua"):
            run((addon / line).read_text(encoding="utf-8"), "@" + line)
    lua.execute("Login()")
    return lua


@pytest.mark.parametrize("unit, stopped, run, mount", [
    ("percent", "0%", "100%", "160%"),
    ("second", "0.0 yd/s", "7.0 yd/s", "11.2 yd/s"),
    ("minute", "0 yd/min", "420 yd/min", "672 yd/min"),
    ("hour", "0 yd/h", "25,200 yd/h", "40,320 yd/h"),
])
def test_units(unit, stopped, run, mount):
    lua = load()
    lua.execute(f'SlashCmdList.KODOMETER("{unit}")')
    for speed, expected in ((0, stopped), (7, run), (11.2, mount)):
        lua.execute(f"SPEED = {speed} Tick()")
        assert lua.eval("TEXT.text") == expected == lua.eval("BROKER.text")


def test_left_click_cycles_all_four_units_and_choice_is_kept():
    lua = load()
    seen = []
    for _ in range(4):
        lua.execute('FRAME.scripts.OnClick(FRAME, "LeftButton")')
        seen.append(lua.eval("KodometerDB.unit"))
    assert seen == ["hour", "percent", "second", "minute"]
    lua = load('KodometerDB = { unit = "percent", position = { "TOP", "TOP", 1, 2 } }')
    assert lua.eval("TEXT.text") == "0%" and lua.eval("FRAME.point[1]") == "TOP"


def test_damaged_saved_settings_fall_back():
    lua = load('KodometerDB = { unit = "furlong", locked = 3 } KodometerCharDB = 7')
    assert lua.eval("KodometerDB.unit") == "minute" and lua.eval("KodometerDB.locked") is False


def test_plainsrunning_bar():
    lua = load()
    lua.execute("Tick()")
    assert lua.eval("BAR.value") == 0
    lua.execute("STACKS = 12 Tick()")
    assert lua.eval("BAR.value") == 12
    lua.execute("STACKS = 30 Tick() FRAME.scripts.OnEnter(FRAME)")
    assert "Plainsrunning: +60% (30/30)" in list(lua.eval("TIP").values())
    lua.execute("STACKS = nil Tick()")
    assert lua.eval("BAR.value") == 0


def test_bar_is_for_tauren_only():
    lua = load()
    assert lua.eval("BAR.shown") and lua.eval("FRAME.height") == 38
    lua.execute('SlashCmdList.KODOMETER("bar")')
    assert not lua.eval("BAR.shown")
    lua.execute('RACE = "Orc" KodometerDB = nil Login()')
    assert not lua.eval("BAR.shown") and lua.eval("FRAME.height") == 26


def test_secret_speed_is_shown_raw_and_not_recorded_or_sent_to_titan():
    lua = load()
    with pytest.raises(lupa.LuaError):
        lua.execute("return SECRET * 60")  # the stub really refuses arithmetic
    lua.execute("SPEED = 7 Tick() before = KodometerCharDB.distance SPEED = SECRET Tick()")
    assert lua.eval("rawequal(TEXT.text, SECRET)")
    assert lua.eval("BROKER.text") == "--"
    assert lua.eval("KodometerCharDB.distance == before")
    lua.execute("FRAME.scripts.OnEnter(FRAME)")
    assert any("hiding your speed" in line for line in lua.eval("TIP").values())
    lua.execute("SPEED = 7 Tick()")
    assert lua.eval("TEXT.text") == "420 yd/min" == lua.eval("BROKER.text")


@pytest.mark.parametrize("state", [
    'STACKS = SECRET', 'STACKS = nil AURAS_SECRET = true', 'AURAS_SECRET = "error"'])
def test_unreadable_stacks_dim_the_bar_and_keep_the_last_value(state):
    lua = load()
    lua.execute(f"STACKS = 20 Tick() {state} Tick() FRAME.scripts.OnEnter(FRAME)")
    assert lua.eval("BAR.value") == 20 and lua.eval("BAR.alpha") < 1


def test_records():
    lua = load()
    lua.execute("SPEED = 7 for i = 1, 100 do Tick(0.1) end")
    lua.execute("MOUNTED = true SPEED = 14 Tick(0.5) TAXI = true SPEED = 30 Tick(10)")
    assert lua.eval("KodometerCharDB.distance") == pytest.approx(77)
    assert lua.eval("KodometerCharDB.topFoot") == 7 and lua.eval("KodometerCharDB.topMounted") == 14
    lua.execute('FRAME.scripts.OnClick(FRAME, "RightButton") MENU["Reset distance and top speeds"].set()')
    assert lua.eval("KodometerCharDB.distance") == 0


def test_menu_lock_hide_and_drag():
    lua = load()
    lua.execute('FRAME.scripts.OnClick(FRAME, "RightButton") MENU["Yards per hour"].set()')
    assert lua.eval('MENU["Yards per hour"].get()') and not lua.eval('MENU["% speed"].get()')
    lua.execute("FRAME.scripts.OnDragStart(FRAME) FRAME.scripts.OnDragStop(FRAME)")
    assert lua.eval("FRAME.moving") and lua.eval("KodometerDB.position[3]") == 5
    lua.execute('FRAME.moving = nil SlashCmdList.KODOMETER("lock") FRAME.scripts.OnDragStart(FRAME)')
    assert not lua.eval("FRAME.moving")
    lua.execute('MENU["Show readout"].set() SPEED = 7 Tick()')
    assert lua.eval("FRAME.alpha") == 0 and lua.eval("BROKER.text") == "25,200 yd/h"


def test_works_without_titan():
    lua = load("NO_LDB = true")
    lua.execute("SPEED = 7 Tick()")
    assert lua.eval("BROKER") is None and lua.eval("TEXT.text") == "420 yd/min"


STYLES = ["slim", "dial", "trail", "drums", "story"]


@pytest.mark.parametrize("style", STYLES)
@pytest.mark.parametrize("unit", ["percent", "second", "minute", "hour"])
def test_every_style_survives_every_situation(style, unit):
    lua = load(f'KodometerDB = {{ style = "{style}", unit = "{unit}" }}')
    for setup in ("SPEED = 0", "SPEED = 7", "SPEED = 11.2 MOUNTED = true", "SPEED = 32 TAXI = true",
                  "TAXI = false SWIMMING = true SPEED = 4.7", "SPEED = SECRET", "STACKS = 30 SPEED = 11.2",
                  "SPEED = 5000", "STACKS = SECRET SPEED = SECRET", "SPEED = 0"):
        lua.execute(setup + " for i = 1, 30 do Tick(0.03) end")


def test_shift_click_cycles_looks_and_each_is_kept():
    lua = load()
    seen = []
    for _ in STYLES:
        lua.execute('SHIFT = true FRAME.scripts.OnClick(FRAME, "LeftButton")')
        seen.append(lua.eval("KodometerDB.style"))
    assert seen == ["dial", "trail", "drums", "story", "slim"]
    assert lua.eval("KodometerDB.unit") == "minute"
    assert load('KodometerDB = { style = "sundial" }').eval("KodometerDB.style") == "slim"


def test_look_size_and_background_from_the_menu():
    lua = load()
    lua.execute('FRAME.scripts.OnClick(FRAME, "RightButton") MENU["Dial"].set() MENU["Large"].set() MENU["Background"].set()')
    assert lua.eval("FRAME.width") == 108 and lua.eval("FRAME.height") == 104 + 12
    assert lua.eval("FRAME.scale") == 1.3 and lua.eval("KodometerDB.background") is False


def test_dial_needle():
    lua = load('KodometerDB = { style = "dial" }')
    lua.execute("for i = 1, 100 do Tick(0.05) end")
    assert lua.eval("VIEW.needle.x") < 0 and lua.eval("VIEW.needle.y") < 0  # stopped: lower left
    lua.execute("SPEED = 8.75 for i = 1, 100 do Tick(0.05) end")  # half of the dial's 250%
    assert lua.eval("VIEW.needle.x") == pytest.approx(0, abs=0.1) and lua.eval("VIEW.needle.y") > 30
    lua.execute("SPEED = 40 for i = 1, 100 do Tick(0.05) end")
    assert lua.eval("VIEW.needle.x") > 0 and lua.eval("VIEW.needle.y") < 0  # pegged: lower right


@pytest.mark.parametrize("unit, speed, digits", [
    ("percent", 7, "100"), ("second", 11.2, "112"), ("minute", 14, "0840"), ("hour", 7, "025200")])
def test_drums_settle_on_the_speed(unit, speed, digits):
    lua = load(f'KodometerDB = {{ style = "drums", unit = "{unit}" }}')
    lua.execute(f"SPEED = {speed} for i = 1, 200 do Tick(0.05) end")
    drums = [d for d in lua.eval("VIEW.drums").values() if d.shown]
    assert "".join(str(d.now.text) for d in reversed(drums)) == digits
    assert all(d.now.point[3] == 0 for d in drums)  # none stuck half-turned
    assert not lua.eval("TEXT.shown")
    lua.execute("SPEED = SECRET Tick()")  # the drums can't show a secret, so the text steps in
    assert lua.eval("TEXT.shown") and not any(d.shown for d in lua.eval("VIEW.drums").values())


def test_trail_moves_with_you_and_stops_with_you():
    lua = load('KodometerDB = { style = "trail" }')
    lua.execute("SPEED = 7 Tick(0.1) Tick(0.1) moved = VIEW.travelled")
    assert lua.eval("moved") > 0
    lua.execute("SPEED = 0 Tick(0.1) rest = VIEW.travelled Tick(0.1)")
    assert lua.eval("VIEW.travelled == rest")


def test_storyteller_waits_for_a_pace_to_settle():
    lua = load('KodometerDB = { style = "story" } math.random = function() return 1 end')
    lua.execute("Tick(0.1)")
    assert lua.eval("VIEW.words.text") == "Rooted like a mesa"
    lua.execute("SPEED = 7 Tick(0.1)")
    assert lua.eval("VIEW.words.text") == "Rooted like a mesa"
    lua.execute("for i = 1, 10 do Tick(0.1) end")
    assert lua.eval("VIEW.words.text") == "Trotting along"
    lua.execute("SPEED = SECRET for i = 1, 10 do Tick(0.1) end")
    assert lua.eval("VIEW.words.text") == "Too swift for the scribes"


def visible(lua):
    assert lua.eval("FRAME.alpha == 1") == lua.eval("FRAME.mouse")  # never an invisible click-blocker
    return lua.eval("FRAME.alpha") == 1


def test_hides_in_combat_by_default_while_titan_keeps_going():
    # Settings saved by an older version get the new default too.
    lua = load('KodometerDB = { unit = "minute", showFrame = true }')
    assert visible(lua)
    lua.execute("Fight(true) SPEED = 7 Tick()")
    assert not visible(lua) and lua.eval("BROKER.text") == "420 yd/min"
    lua.execute("Fight(false)")
    assert visible(lua)


def test_hide_in_combat_can_be_turned_off_and_stays_off():
    lua = load()
    lua.execute('FRAME.scripts.OnClick(FRAME, "RightButton") MENU["Hide in combat"].set() Fight(true)')
    assert visible(lua) and not lua.eval('MENU["Hide in combat"].get()')
    lua.execute('SlashCmdList.KODOMETER("combat")')  # takes effect at once, mid-fight
    assert not visible(lua)
    assert load("KodometerDB = { hideInCombat = false }").eval("KodometerDB.hideInCombat") is False


def test_leaving_combat_does_not_show_a_readout_you_hid():
    lua = load("KodometerDB = { showFrame = false }")
    lua.execute("Fight(true) Fight(false)")
    assert not visible(lua)


def test_reload_during_a_fight_starts_hidden():
    lua = load()
    lua.execute("COMBAT = true Login()")
    assert not visible(lua)
