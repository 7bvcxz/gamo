extends RefCounted
## The few words the game writes. English, and Korean where the player's device says Korean. Every word is here and nowhere else:
## tools/build_font.cjs cuts the Korean font down to the letters of this file, and tests/test_art.gd fails when a letter is missing from it.
## Rule of the house: a picture first, a word only where the owner asked for one (#249: what a field gives is named).

const WORDS := {
	"harvest": {"en": "Harvest Speed", "ko": "수확 속도"},
	"price": {"en": "Sale Price", "ko": "판매 값"},
	"walk": {"en": "Walk Speed", "ko": "걷는 속도"},
	"demo_free": {"en": "DEMO  FREE", "ko": "체험판 무료"},
	"play": {"en": "Play", "ko": "시작"},
	"continue": {"en": "Continue", "ko": "이어하기"},
	"guide_hit": {"en": "Hit a corn plant", "ko": "옥수수를 치세요"},
	"guide_one": {"en": "Harvest a corn", "ko": "옥수수 하나 거두기"},
	"guide_ten": {"en": "Harvest corn", "ko": "옥수수 거두기"},
	"guide_pop": {"en": "Make popcorn", "ko": "팝콘 만들기"},
	"guide_popping": {"en": "Popping…", "ko": "튀기는 중…"},
	"guide_take": {"en": "Take the popcorn", "ko": "팝콘 꺼내기"},
	"guide_sell": {"en": "Sell popcorn", "ko": "팝콘 팔기"},
	"guide_hand": {"en": "Upgrade your hand", "ko": "손 업그레이드"},
}

static var lang := ""                      # "en" or "ko"; "" until it is asked for the first time. A test sets it

static func say(key: String) -> String:
	if lang == "":
		lang = "ko" if OS.get_locale_language() == "ko" else "en"
	return String(WORDS[key][lang])

## The Korean letters come after the engine's own font, once.
static func add_font() -> void:
	var base: Font = ThemeDB.fallback_font
	var mine: Font = load("res://assets/fonts/NotoSansKR-subset.ttf")
	if base == null or mine == null or base.fallbacks.has(mine):
		return
	var list: Array[Font] = base.fallbacks.duplicate()
	list.append(mine)
	base.fallbacks = list
