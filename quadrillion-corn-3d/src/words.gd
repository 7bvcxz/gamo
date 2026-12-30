extends RefCounted
## The few words the game writes. English, and Korean where the player's device says Korean. Every word is here and nowhere else:
## tools/build_font.cjs cuts the Korean font down to the letters of this file, and tests/test_art.gd fails when a letter is missing from it.
## Rule of the house: a picture first, a word only where the owner asked for one (#249: what a field gives is named).

const WORDS := {
	"harvest": {"en": "Harvest Speed", "ko": "수확 속도"},
	"price": {"en": "Sale Price", "ko": "판매 값"},
	"walk": {"en": "Walk Speed", "ko": "걷는 속도"},
	"demo_free": {"en": "DEMO  FREE", "ko": "체험판 무료"},
	"continue": {"en": "Continue", "ko": "이어하기"},
	"new_game": {"en": "New Game", "ko": "새 게임"},
	"settings": {"en": "Settings", "ko": "설정"},
	"exit": {"en": "Exit", "ko": "종료"},
	"empty": {"en": "Empty", "ko": "빈 슬롯"},
	"broken": {"en": "Can't be read", "ko": "읽을 수 없음"},
	"other": {"en": "Newer version", "ko": "더 새 버전의 저장"},
	"replace": {"en": "Replace slot %d only?", "ko": "%d번 슬롯만 새로 시작할까요?"},
	"replace_yes": {"en": "Replace", "ko": "새로 시작"},
	"cancel": {"en": "Cancel", "ko": "취소"},
	"stopped": {"en": "Saved. You can close this page.", "ko": "저장했습니다. 이 페이지를 닫아도 됩니다."},
	"to_title": {"en": "Title", "ko": "처음 화면"},
	"buy": {"en": "Upgrade", "ko": "업그레이드"},
	"up_hand": {"en": "Strong Hand", "ko": "센 손"},
	"up_bag": {"en": "Corn Bag", "ko": "옥수수 가방"},
	"up_quick": {"en": "Quick Hands", "ko": "빠른 손"},
	"up_wide": {"en": "Many Hands", "ko": "여러 손"},
	"up_grip": {"en": "Strong Rake", "ko": "센 갈퀴"},
	"up_fist": {"en": "Iron Fist", "ko": "한 방"},
	"up_sweep": {"en": "Fast Rake", "ko": "빠른 갈퀴"},
	"up_tines": {"en": "Wide Rake", "ko": "넓은 갈퀴"},
	"up_nozzle": {"en": "Big Suction", "ko": "센 청소기"},
	"up_motor": {"en": "Fast Vacuum", "ko": "빠른 청소기"},
	"up_cone": {"en": "Long Vacuum", "ko": "먼 청소기"},
	"up_drum": {"en": "Bigger Bucket", "ko": "큰 통"},
	"up_trigger": {"en": "Fast Gun", "ko": "빠른 총"},
	"up_loader": {"en": "Quick Loading", "ko": "빠른 장전"},
	"up_reload": {"en": "Fast Rocket", "ko": "빠른 로켓"},
	"up_thrust": {"en": "Far Rocket", "ko": "멀리 가는 로켓"},
	"up_blast": {"en": "Big Blast", "ko": "큰 폭발"},
	"up_feet": {"en": "Fast Feet", "ko": "빠른 발"},
	"up_kettle": {"en": "Popping Time", "ko": "튀기는 시간"},
	"up_pots": {"en": "More Pots", "ko": "냄비 더하기"},
	"up_yield": {"en": "Long Reach", "ko": "닿는 거리"},
	"up_purse": {"en": "Better Price", "ko": "좋은 값"},
	"guide_hit": {"en": "Hit a corn plant", "ko": "옥수수를 치세요"},
	"guide_one": {"en": "Harvest a corn", "ko": "옥수수 하나 거두기"},
	"guide_ten": {"en": "Harvest corn", "ko": "옥수수 거두기"},
	"guide_pop": {"en": "Make popcorn", "ko": "팝콘 만들기"},
	"guide_popping": {"en": "Popping…", "ko": "튀기는 중…"},
	"guide_take": {"en": "Take the popcorn", "ko": "팝콘 꺼내기"},
	"guide_sell": {"en": "Sell popcorn", "ko": "팝콘 팔기"},
	"guide_hand": {"en": "Upgrade your hand", "ko": "손 업그레이드"},
	"guide_field": {"en": "Cut the whole field", "ko": "밭 모두 거두기"},
	"guide_gate": {"en": "Open the gate", "ko": "열쇠로 문 열기"},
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
