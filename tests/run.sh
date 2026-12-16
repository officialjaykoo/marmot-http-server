#!/usr/bin/env bash
# Tests of this package against a marmot executable:  MARMOT=/path/to/marmot bash tests/run.sh
#
# - tests/packages     the packages the tests use, one `name path` per line (path relative to this
#                      repository; `.` is this package). They are added with `marmot add <path>@HEAD`, so
#                      commit before running.
# - tests/permissions.json  (optional) the "permissions" of the test project's marmot.json.
# - tests/check.cases  checker cases (see its first lines).
# - tests/run/<name>/  a program `main.marmot.ts` and, per run N, `N.args` (one argument per line),
#                      `N.stdout`, `N.stderr` (optional) and `N.code`: the built program is run with
#                      MARMOT_LEAK_CHECK=1 (no heap value may be left) and must print exactly that.
# Exit code 0 only when every case passes.
set -u
here="$(cd "$(dirname "$0")/.." && pwd)"
marmot="${MARMOT:-marmot}"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
proj="$tmp/project"
mkdir -p "$proj"
perm='{}'
[ -f "$here/tests/permissions.json" ] && perm="$(cat "$here/tests/permissions.json")"
printf '{ "name": "package-tests", "permissions": %s }\n' "$perm" > "$proj/marmot.json"
fail=0
pass=0
bad() { echo "FAIL $1"; shift; [ $# -gt 0 ] && printf '%s\n' "$@" | head -20; fail=$((fail + 1)); }
ok() { pass=$((pass + 1)); }

if [ -f "$here/tests/packages" ]; then
  while read -r name path; do
    [ -z "$name" ] && continue
    (cd "$proj" && "$marmot" add "$(cd "$here/$path" && pwd)@HEAD" --as "$name" > /dev/null) || { echo "cannot add package $name"; exit 2; }
  done < "$here/tests/packages"
  (cd "$proj" && "$marmot" fetch > /dev/null) || { echo "marmot fetch failed"; exit 2; }
fi

# ---- check cases
if [ -f "$here/tests/check.cases" ]; then
  mkdir -p "$proj/cases"
  awk -v dir="$proj/cases" '
    /^#/ && !name { next }
    /^=== / { name = substr($0, 5); file = dir "/" name ".marmot.ts"; exp = dir "/" name ".expect"; head = 1; printf "" > file; printf "" > exp; next }
    name && head && /^expect: / { print substr($0, 9) > exp; next }
    name && head && /^message: / { print $0 >> exp; next }
    name { head = 0; print > file }
  ' "$here/tests/check.cases"
  for src in "$proj"/cases/*.marmot.ts; do
    name="$(basename "$src" .marmot.ts)"
    want="$(sed -n 1p "$proj/cases/$name.expect")"
    msg="$(sed -n 's/^message: //p' "$proj/cases/$name.expect")"
    out="$(cd "$proj" && "$marmot" check "cases/$name.marmot.ts" 2>&1)"
    code=$?
    case "$want" in
      clean) [ $code -eq 0 ] && ok || bad "check $name (want clean)" "$out" ;;
      error) [ $code -ne 0 ] && ok || bad "check $name (want an error)" ;;
      *) if printf '%s' "$out" | grep -q "\[$want\]"; then
           if [ -n "$msg" ] && ! printf '%s' "$out" | grep -qF "$msg"; then bad "check $name (message differs)" "$out"; else ok; fi
         else bad "check $name (want $want)" "$out"; fi ;;
    esac
  done
fi

# ---- run cases
for dir in "$here"/tests/run/*/; do
  [ -d "$dir" ] || continue
  name="$(basename "$dir")"
  mkdir -p "$proj/run"
  cp -r "$dir" "$proj/run/$name"
  built="$proj/out/$name"
  if ! (cd "$proj" && "$marmot" build "run/$name/main.marmot.ts" --out "$built" > "$tmp/build.log" 2>&1); then
    bad "build $name" "$(cat "$tmp/build.log")"
    continue
  fi
  exe="$built/main"
  [ -f "$exe.exe" ] && exe="$exe.exe"
  for argsf in "$dir"/*.args; do
    n="$(basename "$argsf" .args)"
    args=()
    while IFS= read -r line || [ -n "$line" ]; do args+=("${line%$'\r'}"); done < "$argsf"
    work="$tmp/work-$name-$n"
    mkdir -p "$work"
    (cd "$work" && MARMOT_LEAK_CHECK=1 "$exe" "${args[@]+"${args[@]}"}" > "$tmp/stdout" 2> "$tmp/stderr")
    code=$?
    want_code="$(cat "$dir/$n.code")"
    tr -d '\r' < "$tmp/stdout" > "$tmp/stdout.n"
    problems=()
    [ "$code" = "$want_code" ] || problems+=("exit code $code, want $want_code")
    cmp -s "$tmp/stdout.n" "$dir/$n.stdout" || problems+=("stdout differs: $(diff "$tmp/stdout.n" "$dir/$n.stdout" | head -5)")
    # stderr: the program's own text, without the leak report that MARMOT_LEAK_CHECK adds
    grep -v '^marmot: \(live objects\|reused\)' "$tmp/stderr" | tr -d '\r' > "$tmp/stderr.n"
    if [ -f "$dir/$n.stderr" ]; then cmp -s "$tmp/stderr.n" "$dir/$n.stderr" || problems+=("stderr differs: $(diff "$tmp/stderr.n" "$dir/$n.stderr" | head -5)"); fi
    if [ "$want_code" = 0 ] && ! grep -q 'live objects: 0' "$tmp/stderr"; then problems+=("heap values left: $(grep 'live objects' "$tmp/stderr")"); fi
    if [ ${#problems[@]} -eq 0 ]; then ok; else bad "run $name $n" "${problems[@]}"; fi
  done
done


# ---- `marmot test` folders: tests/test/<name>/ holds *.test.marmot.ts files and `expected.txt`
# (lines that must appear in the output, trimmed) and optional `code` (the exit code, default 0)
for dir in "$here"/tests/test/*/; do
  [ -d "$dir" ] || continue
  name="$(basename "$dir")"
  mkdir -p "$proj/test"
  cp -r "$dir" "$proj/test/$name"
  out="$(cd "$proj" && MARMOT_RC_CHECK=1 "$marmot" test "test/$name" 2>&1)"
  code=$?
  want_code=0
  [ -f "$dir/code" ] && want_code="$(cat "$dir/code")"
  problems=()
  [ "$code" = "$want_code" ] || problems+=("exit code $code, want $want_code")
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [ -z "$line" ] && continue
    printf '%s\n' "$out" | sed 's/^[[:space:]]*//; s/\r$//' | grep -qxF -- "$line" || problems+=("missing line: $line")
  done < "$dir/expected.txt"
  if [ ${#problems[@]} -eq 0 ]; then ok; else bad "test $name" "${problems[@]}" "$out"; fi
done

echo "passed $pass, failed $fail"
[ $fail -eq 0 ]
