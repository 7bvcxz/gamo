extends RefCounted
## The few words the game writes. English, and Korean where the player's device says Korean. Every word is here and nowhere else:
## tools/build_font.cjs cuts the Korean font down to the letters of this file, and tests/test_art.gd fails when a letter is missing from it.
## Rule of the house: a picture first, a word only where the owner asked for one (#249: what a field gives is named).

const WORDS := {
	"harvest": {"en": "Harvest Speed", "ko": "수확 속도"},
	"price": {"en": "Sale Price", "ko": "판매 값"},
	"walk": {"en": "Walk Speed", "ko": "걷는 속도"},
	"for_good": {"en": "Permanent Bonuses", "ko": "누적 효과"},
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
	"up_hone": {"en": "Quick Swing", "ko": "빠른 낫질"},
	"up_long_blade": {"en": "Long Blade", "ko": "긴 날"},
	"up_wide_swing": {"en": "Wide Swing", "ko": "넓은 낫질"},
	"up_coil": {"en": "Quick Spark", "ko": "빠른 불꽃"},
	"up_links": {"en": "More Jumps", "ko": "더 멀리 번짐"},
	"up_leap": {"en": "Long Jumps", "ko": "긴 도약"},
	"up_spin": {"en": "Fast Disc", "ko": "빠른 원반"},
	"up_far_throw": {"en": "Far Throw", "ko": "멀리 던지기"},
	"up_rim": {"en": "Wide Disc", "ko": "넓은 원반"},
	"up_whirl": {"en": "Quick Blades", "ko": "빠른 날"},
	"up_span": {"en": "Wide Ring", "ko": "넓은 고리"},
	"up_edge": {"en": "Sharp Blades", "ko": "날카로운 날"},
	"up_cell": {"en": "Quick Charge", "ko": "빠른 충전"},
	"up_lens": {"en": "Wide Beam", "ko": "넓은 빛"},
	"up_focus": {"en": "Long Beam", "ko": "멀리 가는 빛"},
	"up_crate": {"en": "Big Crate", "ko": "큰 상자"},
	"up_wheels": {"en": "Fast Wheels", "ko": "빠른 바퀴"},
	"up_blades": {"en": "Sharp Blades", "ko": "날랜 칼날"},
	"up_bucket": {"en": "Popcorn Bucket", "ko": "팝콘 통"},
	"up_rollers": {"en": "Fast Delivery", "ko": "빠른 배달"},
	"up_scoop": {"en": "Quick Scoop", "ko": "빠른 담기"},
	"up_feet": {"en": "Fast Feet", "ko": "빠른 발"},
	"up_kettle": {"en": "Popping Time", "ko": "튀기는 시간"},
	"up_pots": {"en": "More Pots", "ko": "냄비 더하기"},
	"up_yield": {"en": "Long Reach", "ko": "닿는 거리"},
	"up_sack": {"en": "Popcorn Bag", "ko": "팝콘 봉지"},
	"up_magnet": {"en": "Wide Pickup", "ko": "멀리 줍기"},
	"up_purse": {"en": "Better Price", "ko": "좋은 값"},
	"guide_hit": {"en": "Hit a corn plant", "ko": "옥수수를 치세요"},
	"guide_one": {"en": "Harvest a corn", "ko": "옥수수 하나 거두기"},
	"guide_ten": {"en": "Harvest corn", "ko": "옥수수 거두기"},
	"guide_pop": {"en": "Make popcorn", "ko": "팝콘 만들기"},
	"guide_popping": {"en": "Popping…", "ko": "튀기는 중…"},
	"guide_take": {"en": "Take the popcorn", "ko": "팝콘 꺼내기"},
	"guide_sell": {"en": "Sell popcorn", "ko": "팝콘 팔기"},
	"guide_hand": {"en": "Upgrade your hand", "ko": "손 업그레이드"},
	"guide_bag": {"en": "Get a bigger bag", "ko": "가방 키우기"},
	"guide_field": {"en": "Cut the whole field", "ko": "밭 모두 거두기"},
	"guide_gate": {"en": "Open the gate", "ko": "열쇠로 문 열기"},
	"more_hit": {"en": "Stand close and swing.", "ko": "가까이 서서 치면 돼요."},
	"more_one": {"en": "Keep hitting until it falls.", "ko": "쓰러질 때까지 치세요."},
	"more_ten": {"en": "Ten corn make one popcorn.", "ko": "열 개로 팝콘 하나를 만들어요."},
	"more_pop": {"en": "Stand by the red machine.", "ko": "빨간 기계 앞에 서세요."},
	"more_need": {"en": "It takes ten corn.", "ko": "옥수수 열 개가 있어야 해요."},
	"more_popping": {"en": "It is ready in a moment.", "ko": "조금만 기다리세요."},
	"more_take": {"en": "It waits in the machine.", "ko": "기계 앞에 서면 나와요."},
	"more_sell": {"en": "Stand by the striped stall.", "ko": "줄무늬 판매대 앞에 서세요."},
	"more_hand": {"en": "Hit harder for $5.", "ko": "$5로 더 세게 쳐요."},
	"more_bag": {"en": "Carry more. You may skip it.", "ko": "더 많이 들어요. 안 사도 돼요."},
	"more_field": {"en": "The last one leaves a key.", "ko": "다 거두면 열쇠가 나와요."},
	"more_gate": {"en": "Take the key to the gate.", "ko": "열쇠를 들고 문으로 가세요."},
	"help_hit": {"en": "Click, or press %s.", "ko": "클릭하거나 %s 키를 누르세요."},
	"help_hit_touch": {"en": "Press the big hand.", "ko": "큰 손 단추를 누르세요."},
	"help_one": {"en": "Stay with the same plant.", "ko": "같은 옥수수를 계속 치세요."},
	"help_ten": {"en": "Hold the button and walk.", "ko": "누른 채로 걸어 보세요."},
	"help_arrow": {"en": "Follow the arrow.", "ko": "화살표를 따라가세요."},
	"help_hand": {"en": "Press %s.", "ko": "%s 키를 누르세요."},
	"help_hand_touch": {"en": "Press the button above.", "ko": "바로 위의 단추를 누르세요."},
	"help_gate": {"en": "Face the gate and hit.", "ko": "문을 보고 치기를 누르세요."},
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
