#!/usr/bin/env bash
target="$1"
ops="$2"
format="${3:-}"

if [ -z "$format" ]; then
  case "$target" in
  *.toml) format="toml" ;;
  *) format="json" ;;
  esac
fi

mkdir -p "$(dirname "$target")"

tmp=$(mktemp)
trap 'rm -f "$tmp" "$tmp.out"' EXIT

case "$format" in
toml)
  if [ -s "$target" ]; then yq -p toml -o json '.' "$target" >"$tmp"; else echo '{}' >"$tmp"; fi
  ;;
*)
  if [ -s "$target" ]; then cp "$target" "$tmp"; else echo '{}' >"$tmp"; fi
  ;;
esac

# Each op is either:
# - {path: [..], value, strategy}: `replace` sets the value at `path`; `merge`
#   deep-merges objects and replaces anything else.
# - {mergeKey: ".col" | ".col[].prop", value, strategy}: extracts the collection
#   at the selector from `value` and merges maps by key or arrays by property.
# shellcheck disable=SC2016
filter='def parse_merge_key($mk):
  if ($mk | contains("[]")) then
    ($mk | split("[]")) as $parts
    | {
        col: ($parts[0] | ltrimstr(".") | split(".") | map(select(length > 0))),
        key: ($parts[1] | ltrimstr(".") | split(".") | map(select(length > 0)))
      }
  else
    {
      col: ($mk | ltrimstr(".") | split(".") | map(select(length > 0))),
      key: null
    }
  end;

reduce $ops_doc[0][] as $op (.;
  if ($op.mergeKey // null) != null then
    (parse_merge_key($op.mergeKey)) as $mk
    | ($op.value | getpath($mk.col)) as $val
    | if $op.strategy == "replace" then
        setpath($mk.col; $val)
      elif $mk.key != null then
        ($val | map(getpath($mk.key))) as $keys
        | setpath($mk.col;
            [(getpath($mk.col) | if type == "array" then . else [] end)[]
              | select((getpath($mk.key) // null) as $k | ($keys | index($k)) == null)] + $val)
      else
        setpath($mk.col;
          (getpath($mk.col) | if type == "object" then . else {} end) + $val)
      end
  elif $op.strategy == "merge" and (getpath($op.path) | type) == "object" and ($op.value | type) == "object" then
    setpath($op.path; getpath($op.path) * $op.value)
  else
    setpath($op.path; $op.value)
  end)'

jq --slurpfile ops_doc "$ops" "$filter" "$tmp" >"$tmp.out"
mv "$tmp.out" "$tmp"

case "$format" in
toml) yq -p json -o toml '.' "$tmp" >"$target" ;;
*) cp "$tmp" "$target" ;;
esac

chmod 600 "$target"
