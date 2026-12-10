#!/usr/bin/env bash
# RUN-20261210-13ef57 (EXP-20261210-139qnt): profile the T0 nix-unit suite by group, then run it
# as K parallel shards (groups assigned longest-first by the profiled cost) for K = 1..4.
# Run from the repo root at the recorded commit. Writes profile.tsv, shards.tsv and logs into
# this run's directory and one ===RESULT=== line on stdout.
set -euo pipefail
root=$(pwd)
out="$root/notes/runs/RUN-20261210-13ef57"
sys=$(nix eval --impure --raw --expr builtins.currentSystem)
nixunit="$(nix build --no-link --print-out-paths --inputs-from . nixpkgs#nix-unit)/bin/nix-unit"
ulimit -s "$(ulimit -Hs)" 2>/dev/null || true
roots=$(mktemp -d); trap 'rm -rf "$roots"' EXIT

# stamp every line with the seconds since the start
stamp() { perl -MTime::HiRes=time -ne 'BEGIN{$|=1;$t0=time} printf "%.3f\t%s", time-$t0, $_'; }

# 1. profile: one full run through the flake, as neusis-test runs it
"$nixunit" --gc-roots-dir "$roots" --flake ".#tests.$sys" 2>&1 | stamp > "$out/profile.log" || true
# a result line is "<t>\t✅ group.test" (or ❌); its cost is the time since the previous result
perl -ne 'if(/^([\d.]+)\t(?:\S+)\s+([^.\s]+)\.(test\S*)/){ $c{$2}+=$1-$p; $p=$1 } END{ printf "%s\t%.3f\n",$_,$c{$_} for sort { $c{$b}<=>$c{$a} } keys %c }' \
  "$out/profile.log" > "$out/profile.tsv"
profile_wall=$(tail -1 "$out/profile.log" | cut -f1)

# 2. shards: K processes in parallel, each evaluating its groups from the same flake
printf "k\twall_s\tmax_shard_rss_gb\tsum_rss_gb\ttests_passed\n" > "$out/shards.tsv"
best_k=1; best_wall=999999
for k in 1 2 3 4; do
  # longest-processing-time first: each group to the currently lightest shard
  perl -e '
    my $k=shift; my @load=(0)x$k; my @sh=map{[]}1..$k;
    while(<STDIN>){ chomp; my($g,$c)=split/\t/; my $i=0; for my $j(1..$k-1){$i=$j if $load[$j]<$load[$i]}
      $load[$i]+=$c; push @{$sh[$i]},$g }
    for my $i(0..$k-1){ open my $f,">","'"$out"'/shard-'"$k"'-$i.groups"; print $f join(" ",@{$sh[$i]}),"\n" }
  ' "$k" < "$out/profile.tsv"
  start=$(perl -MTime::HiRes=time -e 'printf "%.3f", time')
  pids=()
  for ((i = 0; i < k; i++)); do
    groups=$(sed 's/[^ ][^ ]*/"&"/g' "$out/shard-$k-$i.groups")
    expr="let t = (builtins.getFlake \"git+file://$root\").tests.$sys; in builtins.listToAttrs (map (g: { name = g; value = t.\${g}; }) [ $groups ])"
    /usr/bin/time -l "$nixunit" --gc-roots-dir "$roots" --impure --expr "$expr" \
      > "$out/shard-$k-$i.log" 2>&1 &
    pids+=($!)
  done
  for p in "${pids[@]}"; do wait "$p" || true; done
  wall=$(perl -MTime::HiRes=time -e 'printf "%.1f", time-'"$start")
  rss=$(grep -h "maximum resident set size" "$out"/shard-$k-*.log | awk '{print $1}')
  maxrss=$(printf "%s\n" $rss | sort -n | tail -1 | awk '{printf "%.1f", $1/1e9}')
  sumrss=$(printf "%s\n" $rss | awk '{s+=$1} END {printf "%.1f", s/1e9}')
  passed=$(grep -h "successful" "$out"/shard-$k-*.log | grep -oE "[0-9]+/[0-9]+" | awk -F/ '{p+=$1; n+=$2} END {print p "/" n}')
  printf "%s\t%s\t%s\t%s\t%s\n" "$k" "$wall" "$maxrss" "$sumrss" "$passed" >> "$out/shards.tsv"
  if [ "${passed%/*}" = 428 ] && perl -e "exit !($wall < $best_wall)"; then best_k=$k; best_wall=$wall; fi
done

cat "$out/shards.tsv" >&2
k1=$(awk -F'\t' '$1==1{print $2}' "$out/shards.tsv")
echo "===RESULT=== {\"profile_wall_s\": $profile_wall, \"k1_wall_s\": $k1, \"best_k\": $best_k, \"best_wall_s\": $best_wall, \"speedup\": $(perl -e "printf '%.2f', $k1/$best_wall")}"
