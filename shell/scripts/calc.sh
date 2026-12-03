#!/bin/sh
# Launcher calculator: math, units and currencies via qalc, with friendlier
# phrasing ("10 km in miles", "15% of 80", "72 f to c"). Prints the result,
# or nothing (exit 1) if the query isn't a calculation.
q="$1"
# Calculations start with a number, a bracket, a sign or a maths function
# (so app names like "gimp 2" aren't parsed as units).
printf '%s' "$q" | grep -qiE '^[[:space:]]*([-+(.0-9√π]|(sqrt|cbrt|sin|cos|tan|log|ln|abs|round|floor|ceil|exp)\()' || exit 1

q=$(printf '%s' "$q" | sed -E \
  -e 's/([0-9.]+)[[:space:]]*%[[:space:]]+of[[:space:]]+/\1% * /I' \
  -e 's/[[:space:]]+in[[:space:]]+/ to /I' \
  -e 's/([0-9.])[[:space:]]*(f|fahrenheit)([[:space:]]|$)/\1 °F\3/I' \
  -e 's/([0-9.])[[:space:]]*(c|celsius)([[:space:]]|$)/\1 °C\3/I' \
  -e 's/to[[:space:]]+(f|fahrenheit)$/to °F/I' \
  -e 's/to[[:space:]]+(c|celsius)$/to °C/I')

r=$(qalc -t "$q" 2>/dev/null | tail -n 1)

# Mixed units ("6 mi + 376 yd + …"): give a single decimal in the target unit.
case "$r" in
  *" + "*)
    case "$q" in
      *" to "*)
        lhs=${q% to *}; rhs=${q##* to }
        n=$(qalc -t "($lhs)/($rhs)" 2>/dev/null | tail -n 1)
        [ -n "$n" ] && r="$n $rhs" ;;
    esac ;;
esac

# Reject non-answers: empty, unchanged, or qalc's parse artefacts.
[ -z "$r" ] && exit 1
[ "$r" = "$q" ] && exit 1
case "$r" in *"rem("*|*error*|*Error*) exit 1 ;; esac
printf '%s\n' "$r"
