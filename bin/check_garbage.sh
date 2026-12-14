#!/bin/bash
# List the days the "Garbage" fob was used (from the mesh database), by year and month.
# Writes check_garbage.out next to this script (only when the query worked).
set -o pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
out="$here/check_garbage.out"
sql1="select logtime,cardnumber,result from logs where firstname = 'Garbage' order by logtime;"
sql2="select distinct date(logtime) from logs where firstname = 'Garbage' order by date(logtime);"
perl1='s,\d:\d{2}\.\d+,0,;s,\s+, ,g'
# one "--YYYY-MM--" heading per month (the year is kept: the log goes back years), then the days
perl2='/^\s*(\d{4}-\d{2})-(\d{2})/ and push(@{$d{$1}}, $2);END{for $k (sort keys %d){print "--$k--\n".join("\n",@{$d{$k}})}}'

pw="$(auth get postgres mesh mesh)"
[[ -n $pw ]] || { echo "check_garbage.sh: auth gave no password for postgres mesh mesh (vault locked?)" >&2; exit 1; }

function meshdb() {
  PGPASSWORD="$pw" psql -w -h mesh -U mesh -d mesh
}

echo "TODAY = $(date +'%Y-%m-%d')"

echo "$sql1" | meshdb | perl -lpe "$perl1" | sort | uniq || { echo "check_garbage.sh: query 1 failed" >&2; exit 1; }
echo "=========================="
if echo "$sql2" | meshdb | perl -lne "$perl2" > "$out.new"; then
  mv "$out.new" "$out"
  cat "$out"
else
  rm -f "$out.new"
  echo "check_garbage.sh: query 2 failed; $out left as it was" >&2
  exit 1
fi

# mail it:
#   cat "$out" | maily -s "Garbage collection log" chris.pollitt@gmail.com
