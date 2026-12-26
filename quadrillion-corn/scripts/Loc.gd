extends RefCounted
## Every player-facing word, in English and Korean, behind stable keys.
##
##   Loc.t("hud.upgrade")                      -> "Upgrade" / "강화"
##   Loc.t("tools.harvest_line", {"name": x})  -> "Harvest: {name}" with the placeholder filled
##
## Rules (design: QA_AND_DEBUG.md Step 26):
##  * Keys are display keys only. Simulation ids, save fields and event ids never change with the language;
##    a name on screen is looked up from its id ("tool." + id), never stored.
##  * A key missing from Korean falls back to English; a key missing from both returns the key itself
##    (the unit test refuses that: both tables have exactly the same keys and the same {placeholders}).
##  * The choice is saved in the shared settings file under its own key (Settings merges), and an explicit
##    choice always beats the browser/OS language. Default: Korean if the language starts with "ko", else English.
##  * Hangul needs a font: the engine's fallback font has none, so `install_font()` appends a bundled subset
##    of Noto Sans KR (SIL OFL, assets/fonts/) to ThemeDB.fallback_font. No OS font, no network.

const Settings = preload("res://scripts/Settings.gd")

const SUPPORTED := ["en", "ko"]
const FONT_PATH := "res://assets/fonts/NotoSansKR-subset.ttf"
const NAME_EN := "English"                   # each language is named in itself, in both languages
const NAME_KO := "한국어"
const SECTION := "ui"
const KEY := "locale"

static var locale: String = ""             # "" until the first use; then "en" or "ko"
static var _bus := LocBus.new()
static var _font_done: bool = false


class LocBus extends RefCounted:
	signal changed(locale: String)


const EN := {
	"hud.area": "Area Corn",
	"hud.upgrade": "Upgrade",
	"hud.lv": "Lv {n}",
	"hud.full": "FULL",
	"hud.max": "MAX",
	"tab.upgrades": "Upgrades",
	"tab.tools": "Tools",
	"tab.talents": "Talents",
	"tab.robots": "Robots",
	"tab.world": "World",
	"reset.question": "Start over? All game progress will be deleted.",
	"reset.cancel": "Cancel",
	"reset.confirm": "Reset",
	"settings.reset": "Reset Game",
	"settings.title": "Settings",
	"settings.language": "Language",
	"settings.sound": "Sound",
	"settings.shake": "Screen shake",
	"settings.on": "On",
	"settings.off": "Off",
	"settings.close": "Close",
	"notice.loaded": "Game loaded",
	"notice.recovered": "Save was damaged - restored the previous one",
	"notice.corrupt": "Save could not be read - a copy was kept; new game",
	"notice.new": "New game",
	"notice.resetting": "Resetting...",
	"notice.reset_failed": "Reset could not be saved - the old save may return after a reload. Try again.",
	"notice.other_tab": "The game was reset in another tab. Reload this page.",
	"rotate.title": "Rotate your device",
	"rotate.sub": "This game is played sideways",
	"popup.full": "FULL",
	"popup.all": "ALL CORN COLLECTED",
	"popup.golden_found": "Golden corn found! +1",
	"popup.cleared": "CLEARED",
	"popup.refund": "Talents refunded",
	"popup.talent": "Talent",
	"popup.chain": "Chain!",
	"popup.shockwave": "Shockwave!",
	"popup.finale": "GRAND FINALE!",
	"world.locked_gate": "LOCKED",
	"unit.per_s": "/s",
	"up.harvest_speed": "Harvest Speed",
	"up.harvest_amount": "Harvest Amount",
	"up.harvest_damage": "Harvest Damage",
	"up.corn_price": "Corn Price",
	"up.pickup_speed": "Pickup Speed",
	"up.pickup_amount": "Pickup Amount",
	"up.carry_capacity": "Carry Capacity",
	"up.move_speed": "Move Speed",
	"tool.hand": "Hand",
	"tool.pitchfork": "Pitchfork",
	"tool.rake": "Rake",
	"tool.knife": "Knife",
	"tool.boomerang": "Boomerang",
	"tool.vacuum": "Vacuum Cleaner",
	"tool.grenade": "Grenade Launcher",
	"tool.cannon": "Cannon",
	"tool.laser": "Laser Cannon",
	"tool.airstrike": "Airstrike",
	"tool.giant_bomb": "Giant Bomb",
	"pattern.tug": "tug",
	"pattern.poke": "poke",
	"pattern.fan": "fan",
	"pattern.arc": "arc",
	"pattern.boomerang": "boomerang",
	"pattern.cone": "cone",
	"pattern.burst": "burst",
	"pattern.line": "line",
	"pattern.strike": "strike",
	"pattern.wave": "wave",
	"tools.harvest_head": "HARVEST  - cuts standing corn into drops",
	"tools.collect_head": "COLLECT  - picks drops up",
	"tools.active": "ACTIVE NOW",
	"tools.harvest_line": "Harvest: {name}",
	"tools.collect_line": "Collect: {name}",
	"tools.harvest_sub": "{pattern}, {n} plants/action",
	"tools.collect_sub": "reach {r}, {n} ears/action",
	"tools.reach": "reach +{v}",
	"tools.speed": "+{v}/s",
	"tools.amount_plants": "+{n} plants",
	"tools.amount_ears": "+{n} ears",
	"tools.damage": "+{n} dmg",
	"tools.owned": "OWNED",
	"tools.equipped": "EQUIPPED",
	"talent.overkill.name": "Overkill",
	"talent.overkill.text": "excess damage spills on 2 neighbours",
	"talent.chain.name": "Chain Harvest",
	"talent.chain.text": "each cut also hits 1 more plant",
	"talent.shockwave.name": "Shockwave",
	"talent.shockwave.text": "every 8th swing hits all in reach",
	"talent.magnet.name": "Corn Magnet",
	"talent.magnet.text": "ears drift toward you",
	"talent.bottomless.name": "Deep Basket",
	"talent.bottomless.text": "basket holds +60 ears",
	"talent.critical.name": "Critical Sale",
	"talent.critical.text": "every 5th sale pays double",
	"talent.pop_mastery.name": "Pop Mastery",
	"talent.pop_mastery.text": "popcorn pays +30% (no extra corn)",
	"talent.parallel.name": "Parallel Pans",
	"talent.parallel.text": "popcorn stages run 40% faster",
	"talent.overclock.name": "Overclock",
	"talent.overclock.text": "robots swing, pick and walk 25% faster",
	"talent.finale.name": "Grand Finale",
	"talent.finale.text": "every 20th swing: double hit on 12 plants",
	"talent.active": "ACTIVE - tap to undo",
	"talent.needs": "needs {name}",
	"talent.learn": "tap to learn",
	"talent.footer": "Found {found}/{cap}    Unspent {unspent}    Spent {spent}",
	"talent.respec": "Respec (free)",
	"robot.harvester": "Harvester",
	"robot.collector": "Collector",
	"robot.hauler": "Hauler",
	"rup.harvester.move": "Move",
	"rup.harvester.speed": "Swing",
	"rup.harvester.amount": "Amount",
	"rup.harvester.damage": "Damage",
	"rup.collector.move": "Move",
	"rup.collector.range": "Range",
	"rup.collector.speed": "Pick",
	"rup.collector.amount": "Amount",
	"rup.collector.storage": "Storage",
	"rup.hauler.move": "Move",
	"rup.hauler.capacity": "Crates",
	"rup.hauler.loading": "Loading",
	"world.title": "World corn",
	"world.all": "ALL CORN COLLECTED",
	"world.locked": "Clear the first farm to open the Frontier",
	"world.crews": "Crews {a}/{b}",
	"world.fleet": "Fleet Lv {a}  x{m}",
	"world.crew_sub": "a crew = harvester + collector + hauler",
	"world.fleet_sub": "x{n} robots per crew, every level",
	"world.rate": "{n} ears/s",
	"world.eta": "about {n} h to the end (draft)",
	"world.regions": "Regions cleared {n}",
	"world.ground": "ground",
	"world.carried": "carried",
	"world.sold": "sold {n}",
}

const KO := {
	"hud.area": "옥수수",
	"hud.upgrade": "강화",
	"hud.lv": "{n}레벨",
	"hud.full": "가득",
	"hud.max": "최대",
	"tab.upgrades": "강화",
	"tab.tools": "도구",
	"tab.talents": "특성",
	"tab.robots": "로봇",
	"tab.world": "전체 진행",
	"reset.question": "게임을 처음부터 시작할까요? 모든 진행 상황이 삭제됩니다.",
	"reset.cancel": "취소",
	"reset.confirm": "초기화",
	"settings.reset": "게임 초기화",
	"settings.title": "설정",
	"settings.language": "언어",
	"settings.sound": "소리",
	"settings.shake": "화면 진동",
	"settings.on": "켜짐",
	"settings.off": "꺼짐",
	"settings.close": "닫기",
	"notice.loaded": "게임을 불러왔습니다",
	"notice.recovered": "저장 파일이 손상되어 이전 저장으로 복구했습니다",
	"notice.corrupt": "저장을 읽을 수 없어 사본을 보관하고 새 게임을 시작합니다",
	"notice.new": "새 게임",
	"notice.resetting": "초기화하는 중...",
	"notice.reset_failed": "초기화를 저장하지 못했습니다. 다시 불러오면 이전 저장이 돌아올 수 있습니다. 다시 시도하세요.",
	"notice.other_tab": "다른 탭에서 게임이 초기화되었습니다. 이 페이지를 새로고침하세요.",
	"rotate.title": "기기를 가로로 돌려 주세요",
	"rotate.sub": "이 게임은 가로 화면에서 플레이합니다",
	"popup.full": "가득!",
	"popup.all": "모든 옥수수 수확 완료",
	"popup.golden_found": "황금 옥수수 발견! +1",
	"popup.cleared": "정리 완료",
	"popup.refund": "특성 환불됨",
	"popup.talent": "특성",
	"popup.chain": "연쇄!",
	"popup.shockwave": "충격파!",
	"popup.finale": "대단원!",
	"world.locked_gate": "잠김",
	"unit.per_s": "/초",
	"up.harvest_speed": "수확 속도",
	"up.harvest_amount": "수확 수량",
	"up.harvest_damage": "수확 위력",
	"up.corn_price": "옥수수 가격",
	"up.pickup_speed": "채집 속도",
	"up.pickup_amount": "채집 수량",
	"up.carry_capacity": "소지량",
	"up.move_speed": "이동 속도",
	"tool.hand": "손",
	"tool.pitchfork": "쇠스랑",
	"tool.rake": "갈퀴",
	"tool.knife": "칼",
	"tool.boomerang": "부메랑",
	"tool.vacuum": "진공청소기",
	"tool.grenade": "유탄발사기",
	"tool.cannon": "대포",
	"tool.laser": "레이저포",
	"tool.airstrike": "공습",
	"tool.giant_bomb": "대형폭탄",
	"pattern.tug": "맨손",
	"pattern.poke": "찌르기",
	"pattern.fan": "부채꼴",
	"pattern.arc": "휘두르기",
	"pattern.boomerang": "되돌이",
	"pattern.cone": "빨아들임",
	"pattern.burst": "폭발",
	"pattern.line": "직선",
	"pattern.strike": "폭격",
	"pattern.wave": "파동",
	"tools.harvest_head": "수확 - 서 있는 옥수수를 베어 떨어뜨림",
	"tools.collect_head": "채집 - 떨어진 이삭을 줍기",
	"tools.active": "사용 중",
	"tools.harvest_line": "수확: {name}",
	"tools.collect_line": "채집: {name}",
	"tools.harvest_sub": "{pattern}, 1회 {n}그루",
	"tools.collect_sub": "범위 {r}, 1회 {n}개",
	"tools.reach": "범위 +{v}",
	"tools.speed": "+{v}/초",
	"tools.amount_plants": "+{n}그루",
	"tools.amount_ears": "+{n}개",
	"tools.damage": "위력 +{n}",
	"tools.owned": "보유",
	"tools.equipped": "장착중",
	"talent.overkill.name": "과잉 타격",
	"talent.overkill.text": "남은 피해가 이웃 2그루로 번짐",
	"talent.chain.name": "연쇄 수확",
	"talent.chain.text": "벨 때마다 1그루 더 타격",
	"talent.shockwave.name": "충격파",
	"talent.shockwave.text": "8번째 스윙마다 범위 안 전부 타격",
	"talent.magnet.name": "옥수수 자석",
	"talent.magnet.text": "이삭이 몸쪽으로 끌려옴",
	"talent.bottomless.name": "깊은 바구니",
	"talent.bottomless.text": "바구니 +60개",
	"talent.critical.name": "대박 판매",
	"talent.critical.text": "5번째 판매는 두 배",
	"talent.pop_mastery.name": "팝 장인",
	"talent.pop_mastery.text": "팝콘 값 +30%",
	"talent.parallel.name": "병렬 팬",
	"talent.parallel.text": "팝콘 단계 40% 빨라짐",
	"talent.overclock.name": "오버클럭",
	"talent.overclock.text": "로봇 동작 25% 빨라짐",
	"talent.finale.name": "대단원",
	"talent.finale.text": "20번째 스윙: 12그루 2배 타격",
	"talent.active": "배움 - 눌러 취소",
	"talent.needs": "필요: {name}",
	"talent.learn": "눌러서 배우기",
	"talent.footer": "발견 {found}/{cap}    미사용 {unspent}    사용 {spent}",
	"talent.respec": "특성 초기화 (무료)",
	"robot.harvester": "수확 로봇",
	"robot.collector": "채집 로봇",
	"robot.hauler": "운반 로봇",
	"rup.harvester.move": "이동",
	"rup.harvester.speed": "스윙",
	"rup.harvester.amount": "수량",
	"rup.harvester.damage": "위력",
	"rup.collector.move": "이동",
	"rup.collector.range": "범위",
	"rup.collector.speed": "줍기",
	"rup.collector.amount": "수량",
	"rup.collector.storage": "보관량",
	"rup.hauler.move": "이동",
	"rup.hauler.capacity": "상자 수",
	"rup.hauler.loading": "적재",
	"world.title": "전체 진행",
	"world.all": "모든 옥수수 수확 완료",
	"world.locked": "첫 농장을 정리하면 개척지가 열립니다",
	"world.crews": "팀 {a}/{b}",
	"world.fleet": "로봇 부대 {a}레벨  x{m}",
	"world.crew_sub": "한 팀 = 수확 + 채집 + 운반 로봇",
	"world.fleet_sub": "레벨마다 팀당 로봇 x{n}",
	"world.rate": "초당 {n}개",
	"world.eta": "완료까지 약 {n}시간 (초안)",
	"world.regions": "정리한 지역 {n}",
	"world.ground": "땅",
	"world.carried": "운반중",
	"world.sold": "판매 {n}",
}


## "en" or "ko" for a browser/OS language tag ("ko-KR", "ko_KR", "en-US", "", "fr"): Korean only for ko*.
static func from_tag(tag: String) -> String:
	return "ko" if tag.strip_edges().to_lower().begins_with("ko") else "en"


static func _system_tag() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("(navigator.languages && navigator.languages[0]) || navigator.language || ''", true))
	return OS.get_locale()


## The language to start in: the test override, else an explicit saved choice, else the system's.
static func initial() -> String:
	var forced: String = OS.get_environment("QC_LOCALE")
	if SUPPORTED.has(forced):
		return forced
	var saved: Variant = Settings.read(SECTION, KEY, "")
	if typeof(saved) == TYPE_STRING and SUPPORTED.has(saved):
		return saved
	return from_tag(_system_tag())


static func _ensure() -> void:
	if locale == "":
		locale = initial()
	install_font()


## The Korean subset becomes a fallback of the engine's default font, so every draw_string and Label that uses
## the default font draws Hangul (HUD, popups, world text, the rotate card). Done once.
static func install_font() -> void:
	if _font_done:
		return
	_font_done = true
	var f: Font = load(FONT_PATH)
	if f == null:
		return
	var base: Font = ThemeDB.fallback_font
	var list: Array[Font] = base.fallbacks.duplicate()
	if not list.has(f):
		list.append(f)
		base.fallbacks = list


## Change the language now. An unknown language is ignored (never a crash). Saved unless `persist` is false.
static func set_locale(l: String, persist: bool = true) -> bool:
	_ensure()
	if not SUPPORTED.has(l):
		return false
	var changed: bool = l != locale
	locale = l
	if persist:
		Settings.write(SECTION, KEY, l)
	if changed:
		_bus.changed.emit(l)
	return true


static func connect_changed(c: Callable) -> void:
	_bus.changed.connect(c)


static func disconnect_changed(c: Callable) -> void:
	if _bus.changed.is_connected(c):
		_bus.changed.disconnect(c)


static func is_ko() -> bool:
	_ensure()
	return locale == "ko"


static func has_key(key: String, l: String = "en") -> bool:
	return (KO if l == "ko" else EN).has(key)


## The text for a key in the current language, with {name} placeholders filled from `args`.
static func t(key: String, args: Dictionary = {}) -> String:
	_ensure()
	var table: Dictionary = KO if locale == "ko" else EN
	var s: String = ""
	if table.has(key):
		s = String(table[key])
	elif EN.has(key):
		s = String(EN[key])            # fallback: English
	else:
		return key
	for k in args:
		s = s.replace("{" + String(k) + "}", str(args[k]))
	return s


## Same as t() but for a name that may not have a key (an unknown tool id shows its own id, never a missing-key marker).
static func name_of(prefix: String, id: String, fallback: String = "") -> String:
	var key: String = prefix + "." + id
	if EN.has(key):
		return t(key)
	return fallback if fallback != "" else id
