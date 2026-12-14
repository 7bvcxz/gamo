#!/usr/bin/env bash
# GAMO Studio Step 00 -- API-usage census: how many call sites of each time / physics / RNG /
# persistence / bridge API every Godot project has, split into shipped code and tests+tools.
# Read-only (grep). Output is TSV on stdout so a reviewer can re-run and diff it.
#
#   census.sh <checkout-root>
#
# A count is a number of matching LINES, not a judgment: `_process(` in a view is fine, in a
# rule it is a clock-domain question. The audit documents interpret; this only measures.
#
# Limits (read before quoting a number):
# - Lines are matched by regex, so a comment that mentions an API is counted
#   (motorio's 5 `Engine.time_scale` lines include comments; 2 are writes).
# - `shader_time` reads *.gdshader files only; a shader written inline in a .gd string is not
#   scanned (motorio/scripts/ColdFog.gd has one; it does not use TIME).
# - `rng_calls` matches the call names whether they are the global functions or methods on a
#   RandomNumberGenerator object; it says "randomness is used here", not "unseeded".
# - "shipped" vs "tests_tools" is a PATH rule (anything under tests/, tools/ or test/), not
#   each project's export filter. At 427335f8 the two agree for every .gd file.
# - Zero is only as strong as the patterns: bodies/areas/animation/particles are searched in
#   .gd, .tscn and .tres.
set -uo pipefail
ROOT="$(cd "${1:?usage: census.sh <checkout-root>}" && pwd)"
cd "$ROOT"
mapfile -t PROJECTS < <(find . -name project.godot -not -path './.git/*' -not -path '*/.godot/*' -not -path './gamo-studio/*' \
  | sed 's|^\./||; s|/project.godot$||' | sort)

# name<TAB>extended-regex<TAB>file globs (space separated)
PATTERNS=$(cat <<'P'
process_fn	func _process\(	*.gd
physics_process_fn	func _physics_process\(	*.gd
engine_time_scale	Engine\.time_scale	*.gd
physics_ticks_cfg	physics_ticks_per_second|max_physics_steps_per_frame	*.gd project.godot
scene_tree_timer	create_timer\(	*.gd
timer_node	Timer\.new\(\)|type="Timer"	*.gd *.tscn *.tres
tween	create_tween\(	*.gd
animation_player	AnimationPlayer|AnimatedSprite2D|AnimationTree	*.gd *.tscn *.tres
particles	GPUParticles2D|CPUParticles2D	*.gd *.tscn *.tres
shader_time	\bTIME\b	*.gdshader
ticks_wall	Time\.get_ticks_(msec|usec)	*.gd
unix_wall	Time\.get_(unix_time|datetime|date|time)_|OS\.get_unix_time	*.gd
js_bridge	JavaScriptBridge	*.gd
rng_calls	\b(randi|randf|randi_range|randf_range|randomize|pick_random|shuffle)\(	*.gd
rng_object	RandomNumberGenerator	*.gd
seed_call	\bseed\(|\.seed *=	*.gd
physics_body	CharacterBody2D|RigidBody2D|StaticBody2D|AnimatableBody2D|CollisionShape2D|CollisionPolygon2D|PhysicsServer2D|RayCast2D|ShapeCast2D	*.gd *.tscn *.tres
area2d	Area2D	*.gd *.tscn *.tres
move_and_x	move_and_slide\(|move_and_collide\(	*.gd
user_path	user://	*.gd
file_access	FileAccess\.open|ConfigFile\.new|DirAccess\.	*.gd
input_poll	Input\.(is_action|get_action|get_vector|get_axis|is_key|is_mouse)	*.gd
input_event_fn	func _(unhandled_)?input\(|func _gui_input\(	*.gd
audio_play	\.play\(	*.gd
signals_decl	^signal 	*.gd
P
)

is_test_path() { [[ "$1" == */tests/* || "$1" == */tools/* || "$1" == */test/* ]]; }

printf 'project\tmetric\tshipped\ttests_tools\n'
for proj in "${PROJECTS[@]}"; do
  # nested projects are counted on their own, not inside their parent
  mapfile -t NESTED < <(find "$proj" -mindepth 2 -name project.godot -not -path '*/.godot/*' | sed 's|/project.godot$||')
  while IFS=$'\t' read -r name regex globs; do
    [[ -n "$name" ]] || continue
    args=(); for g in $globs; do args+=(--include="$g"); done
    shipped=0; tests=0
    while IFS= read -r file; do
      skip=0; for n in "${NESTED[@]}"; do [[ "$file" == "$n"/* ]] && skip=1; done
      [[ $skip -eq 1 ]] && continue
      c=$(grep -cE "$regex" "$file" 2>/dev/null || true)
      if is_test_path "$file"; then tests=$((tests + c)); else shipped=$((shipped + c)); fi
    done < <(grep -rlE "$regex" "${args[@]}" --exclude-dir=.godot --exclude-dir=node_modules "$proj" 2>/dev/null)
    printf '%s\t%s\t%s\t%s\n' "$proj" "$name" "$shipped" "$tests"
  done <<<"$PATTERNS"
  gd=$(find "$proj" -name '*.gd' -not -path '*/.godot/*' | while read -r f; do s=0; for n in "${NESTED[@]}"; do [[ "$f" == "$n"/* ]] && s=1; done; [[ $s -eq 0 ]] && echo "$f"; done)
  ship_files=$(echo "$gd" | grep -vE '/(tests|tools|test)/' | grep -c . || true)
  test_files=$(echo "$gd" | grep -E '/(tests|tools|test)/' | grep -c . || true)
  ship_loc=$(echo "$gd" | grep -vE '/(tests|tools|test)/' | xargs -r cat 2>/dev/null | wc -l)
  test_loc=$(echo "$gd" | grep -E '/(tests|tools|test)/' | xargs -r cat 2>/dev/null | wc -l)
  printf '%s\t%s\t%s\t%s\n' "$proj" "gd_files" "$ship_files" "$test_files"
  printf '%s\t%s\t%s\t%s\n' "$proj" "gd_loc" "$ship_loc" "$test_loc"
done
