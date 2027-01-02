#!/usr/bin/env python3
"""Writes the adapter's list of the game's functions (studio.json `frame_loop_inventory`) from the code: every function of src/, its class and
what it does. The words are the function's own `##` comment. main.gd's functions touch the engine, the save and the hold, so each is classed
here by hand, and one that is not named stops the tool: that is the question the list is there to ask.

  python3 tools/studio_inventory.py            writes        --check   only says whether the file is what this would write
"""
import json, pathlib, re, sys
here = pathlib.Path(__file__).resolve().parent.parent
manifest = here.parent / 'gamo-studio/adapters/quadrillion-corn-3d/studio.json'
BY_FILE = {'src/rules.gd': 'rule', 'src/field.gd': 'rule', 'src/save.gd': 'io', 'src/settings.gd': 'io', 'src/view/touch.gd': 'environment'}      # src/view/* is presentation
MAIN = {
    '_ready': ('environment', 'takes the quit into its own hands (to save first), asks the web page to say when it goes, makes the view and begins a game'),
    '_physics_process': ('rule', 'one tick: what the hands say goes to the rules, the picture of the tick is made, every ten seconds the game is saved; a pointer the browser took back pauses'),
    '_process': ('presentation', 'the eye between two ticks'),
    '_look': ('presentation', 'the eye, and the arrow at the rim'),
    '_want': ('rule', 'what the hands say in this tick, as an intent'),
    '_notification': ('io', 'saves when the window is asked to close, loses the focus or is put away'),
    '_unhandled_input': ('environment', 'the mouse and the keys: turning, the button, a jump and the pause'),
    'catch_mouse': ('environment', 'the pointer is taken for looking around'),
    '_mind_pointer': ('environment', 'whether the browser has given the pointer, and its return when nobody plays'),
    'new_game': ('rule', 'reads the data, begins the rules with luck_seed or a seed of their own, and goes on from the save when there is one'),
    'save': ('io', "the run into the player's file"),
    '_begin_again': ('rule', 'a new farm, asked for by a press of three seconds: the old one is put away beside the save'),
    'show_now': ('presentation', 'the picture of the rules as they are, whatever they were before'),
    'go_back': ('hold', "Android's Back: closes the tree, then pauses, and on the pause screen saves and leaves"),
    '_input': ('environment', "fingers, and a key that is being chosen on the pause screen"),
    '_fit': ('presentation', 'the size of the canvas, on its side or upright'),
    '_settings_changed': ('io', "the player's keys and the speed of the head: into the engine's table and into their file"),
    '_go_on': ('hold', "the pause screen's button: the game goes on and the pointer is taken again"),
    '_show_page': ('presentation', 'what lies over the world: the pause screen, the tree of upgrades, or nothing'),
    '_press': ('environment', 'a button over the world: its page opens, the hands rest and the world goes on'),
    '_path': ('io', "the player's save, or the QA run's"),
    'may_qa': ('environment', 'whether this build may give QA access: a release may not'),
    '_asks_for_qa': ('environment', 'whether the command or the address asks for QA access'),
    'set_qa': ('rule', "into the QA run, or back to the player's own: each with its own save"),
    '_tool_of': ('environment', 'the tool whose key this is'),
    '_show_title': ('environment', 'the title is put up: time stands, the glass of the game is put away, the eye leaves the player'),
    '_make_picker': ('presentation', 'the page of all tools is made when it is first asked for (#296): a farm in which nobody asks has no node of it'),
    'enter': ('hold', "into the game without choosing a save: on with the one played last, or a new farm in the first empty one (Studio's adapter, tests)"),
    'choose': ('hold', "a save was chosen on the title, to go on with or to begin in: into the game, by the hand that pressed"),
    '_into_the_game': ('hold', "the title is put away and the game's glass is put up; the pointer is taken where a mouse pressed"),
    'saves': ('environment', 'what each of the three saves is, for the title: read, and nothing is changed'),
    'usual_slot': ('environment', 'the save a run takes that does not choose: the one played last, or the first empty one'),
    '_tell_title': ('environment', "a build under test tells the page where the title's buttons are, for a test's finger"),
    'leave': ('environment', "Exit: the program ends; in a browser the game says that the page may be closed"),
    'to_title': ('environment', 'out of the game to the title: the save is written first'),
    '_opens': ('presentation', 'a page comes from a little nearer in the time of a blink; it can be used from its first frame'),
    '_whole_glass': ('environment', "the whole glass, and where the game is on its side the browser is asked to lay the glass down"),
    'handheld': ('environment', 'whether this is a device of fingers held in the hands: asked of the device once'),
    '_tell_glass': ('environment', "a build under test tells the page how its glass lies, for a test's finger"),
    'slot_path': ('io', "where the n-th save is: the player's, a QA run's, or one of the world of regions while that is being built"),
    'regions': ('environment', 'DEVELOPMENT (#257): whether this run is in the world of regions; only a build under test can be asked for it'),
    '_let_go': ('environment', 'whatever the hands held or had asked for is over'),
    '_held': ('environment', 'whether a key that went down on the world is held still'),
    '_rest': ('environment', 'the hands leave the world: the pointer is free and nothing is held'),
    'set_paused': ('hold', 'the game stands, or goes on: no tick passes while it stands'),
    'put_on': ('presentation', 'another theme (#289): a new picture of the same moment is made behind the one that is seen and takes its place; the rules are read and told nothing'),
    '_draw_anew': ('presentation', 'whatever draws itself on the glass draws itself again'),
    '_fade_from': ('presentation', 'the picture as it was lies over the new one for a moment and goes'),
    '_theme_changed': ('io', "a theme that is worn becomes the player's setting: into their file, never into a save"),
    '_tell_theme': ('environment', 'a build under test tells the page which theme is worn and how one is coming'),
    '_tell_lab': ('environment', "a build under test tells the page where the buttons of the page of themes are, for a test's finger"),
    '_open_farm': ('hold', "a save is pressed on the title: a theme that is all but here is waited for, a moment and no longer, and then it is chosen"),
    'show_themes': ('hold', 'the page of the nine themes (#290) is opened from the settings, or shut: the game stands all the while'),
    '_try_music': ('presentation', 'some seconds of the music of a theme that is looked at, or no more of them'),
    '_begin_in': ('presentation', 'a farm is about to be opened in a theme that came while the title was up: its picture is made in that one'),
    '_put_in_place': ('presentation', 'the new picture of the world takes the place of the one before, and what sounds and lies on the glass is dressed as it is'),
    '_asks_for_theme': ('environment', 'whether the command or the address of a build under test asks for a theme'),
}
out, unknown = [], []
for f in sorted((here / 'src').rglob('*.gd')) + sorted((here / 'themes').rglob('*.gd')):      # (what a theme makes itself is a thing of the picture: #291)
    rel = str(f.relative_to(here)); lines = f.read_text(encoding='utf-8').split('\n')
    for i, line in enumerate(lines):
        m = re.match(r'(?:static )?func (\w+)\(', line)
        if not m:
            continue
        name, k, words = m[1], i - 1, []
        while k >= 0 and lines[k].startswith('##'):
            words.insert(0, lines[k].lstrip('#').strip()); k -= 1
        note = ' '.join(words)
        note = re.split(r'(?<=[.:])\s', note)[0].rstrip('.:') if note else name.strip('_').replace('_', ' ')
        kind = BY_FILE.get(rel, 'presentation')
        if rel == 'src/main.gd':
            if name not in MAIN:
                unknown.append(name); continue
            kind, note = MAIN[name]
        row = {'where': f'{rel}:{name}', 'class': kind, 'note': note[:300]}
        if kind == 'hold':
            row['hold_reasons'] = ['paused']
        out.append(row)
if unknown:
    sys.exit('main.gd: say here what these are: ' + ', '.join(unknown))
d = json.loads(manifest.read_text(encoding='utf-8'))
# the rendered runs read the wall clock to say how long a player took: tests, never shipped
domains = [c for c in d['clock_domains'] if not c['where'].startswith('tests/')]
for f in sorted((here / 'tests').rglob('*.gd')):
    text = f.read_text(encoding='utf-8')
    if re.search(r'Time\.get_|get_process_frames|frame_post_draw|create_timer|AudioStreamPlayer3D|\.pitch_scale', text):
        domains.append({'where': f'{f.relative_to(here)}:*', 'domain': 'wall-operational', 'consumer': 'a test of the game: never shipped, the export leaves it out'})
# What a theme colours is a name in the views that asks the worn theme each time it is read (`static var WOOD: Color:` with a getter): it keeps nothing. And what
# a theme is made of lies in the theme's own scripts: a thing of the picture, the same for every run, that no rule reads and no save has.
GETS = "not kept at all: a name that asks the theme that is worn each time it is read (src/theme/look.gd); no rule reads it"
OF_THEMES = {
    'src/theme/look.gd': "the theme that is worn, and what was made of it for the glass: one for the whole program, whichever farm is played; it is the player's setting, in no save and read by no rule, and a checkpoint of the run neither has nor changes it",
    'src/theme/dress.gd': "the lines of the icons and how a colour is written in them, read once out of the game's own files",
    'src/theme/profile.gd': "a theme as its own file says it (themes/<id>/profile.tres): read, and written by nobody while the game runs",
    'src/theme/wardrobe.gd': "the usual theme, made once: whatever else fails is worn over it",
}
outside = [o for o in d['persistence']['outside'] if o['why'] != GETS and o['in'] not in OF_THEMES]
for f in sorted((here / 'src').rglob('*.gd')):
    rel, lines = str(f.relative_to(here)), f.read_text(encoding='utf-8').split('\n')
    if rel in OF_THEMES:
        names = [m[1] for l in lines if (m := re.match(r'(?:@export\w*(?:\([^)]*\))? )?(?:static )?var (\w+)' if rel.endswith('profile.gd') else r'static var (\w+)', l))]
        outside.append({'in': rel, 'names': names, 'how': 'cache', 'why': OF_THEMES[rel]})
    else:
        names = [m[1] for i, l in enumerate(lines) if (m := re.match(r'static var (\w+)[^=]*:\s*(get\b.*|#.*)?$', l)) and ((m[2] or '').startswith('get') or re.match(r'\s+get\b', lines[i + 1]))]
        if names:
            outside.append({'in': rel, 'names': names, 'how': 'cache', 'why': GETS})
same = d['frame_loop_inventory'] == out and d['clock_domains'] == domains and d['persistence']['outside'] == outside
d['clock_domains'] = domains
if '--check' in sys.argv:
    print('inventory', 'current' if same else 'STALE'); sys.exit(0 if same else 1)
d['frame_loop_inventory'] = out
d['persistence']['outside'] = outside
manifest.write_text(json.dumps(d, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
print(f'{len(out)} functions')
