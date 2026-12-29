# shellcheck shell=bash
# The rollout section of worker-disk-policy.sh, which sources this file. Not a script of its own.

# Stands for the secrets of a raw machine config. No block may print it.
token=synthetic-token-marker

# Synthetic machine configs for the rollout, as jq definitions. decoy holds policy keys outside the kubelet.
config='
  def machine_doc($kubelet): {version: "v1alpha1", debug: false, machine: {type: "worker", token: "'"$token"'",
    kubelet: ({image: "example.com/kubelet:v1.35.0", extraMounts: [{destination: "/var/local", options: ["bind"]}]}
      + $kubelet),
    registries: {}, nodeLabels: {"node.longhorn.io/create-default-disk": "true"},
    sysctls: {"vm.nr_hugepages": "1024"}}, cluster: {clusterName: "synthetic"}};
  def host: {apiVersion: "v1alpha1", kind: "HostnameConfig", hostname: "synthetic-host"};
  def decoy: {apiVersion: "v1alpha1", kind: "SyntheticConfig",
    extraConfig: {serializeImagePulls: true, imageMaximumGCAge: "72h"}};
  def other: {imageGCHighThresholdPercent: 80, imageGCLowThresholdPercent: 70, imageMaximumGCAge: "24h",
    containerLogMaxSize: "50Mi", containerLogMaxFiles: 5, serializeImagePulls: false};
  def on_machine(f): map(if .machine then f else . end);
  def drop_empty_registries: if .machine.registries == {} then del(.machine.registries) else . end;'

# The machine document is first, in the middle and last. Two unrelated keys resemble the policy keys.
absent='[machine_doc({}), host, decoy]'
partial_prior='{imageGCHighThresholdPercent: 85, containerLogMaxFiles: 3, serializeImagePulls: false}'
partial="[host, machine_doc({extraConfig: ($partial_prior + {imageMinimumGCAge: \"2m\", maxPods: 200})}), decoy]"
full='[decoy, host, machine_doc({extraConfig: (other + {containerLogMaxWorkers: 2})})]'

add_mirrors='on_machine(.machine.registries = {mirrors: {"example.com": {endpoints: ["https://mirror.example.com"]}}})'

# What the forward patch and the rollback leave. Talos drops machine.registries only when it is empty.
applied='on_machine(.machine.kubelet.extraConfig += $want | drop_empty_registries)'
restored='on_machine(drop_empty_registries)'
overlay='[{machine: {kubelet: {extraConfig: $want}}}]'

# Changes that several cases share: another value of the same type, a longer address, a recreated node.
another='if type == "boolean" then not elif type == "number" then . + 1 else "1" + . end'
longer_ip='(.status.addresses[] | select(.type == "InternalIP").address) += "0"'
new_uid='.metadata.uid = "uid-new"'

# emit DOCS FILE [INPUT]: write a jq array as a multi-document YAML file.
emit() {
  jq --null-input --raw-output --argjson want "$want" "$config $1 | .[] | \"---\", tojson" ${3+"$3"} |
    yq --prettyPrint '.' >"$tmp/$2"
}

# holds FILE DOCS: the YAML file holds exactly these documents.
holds() {
  yq eval-all --output-format=json '[.]' "$tmp/$1" >"$tmp/actual" &&
    jq --exit-status --argjson want "$want" "$config . == ($2)" "$tmp/actual"
}

# holds_json FILE VALUE: the file holds exactly this one JSON value.
holds_json() {
  jq --exit-status --slurp "$config . == [$2]" "$tmp/$1"
}

# Changes to a prepared case. FILE is relative to the temporary directory.
put() { printf '%s' "$2" >"$tmp/$1"; }
drop() { rm "$tmp/$1"; }
edit_json() { jq "$2" "$tmp/$1" >"$tmp/edited" && mv "$tmp/edited" "$tmp/$1"; }
edit() {
  yq eval-all --output-format=json '[.]' "$tmp/$1" >"$tmp/edit" && emit "input | $2" "$1" "$tmp/edit"
}

# digest FILE: the contract digest of a config and the recorded prior values.
digest() {
  { yq -o=json -I=0 '.' "$tmp/$1" | jq -S -c . && jq -S -c . "$tmp/work/prior.json"; } |
    shasum -a 256 | cut -d ' ' -f 1
}

# forged COMMAND...: make the digest match the change, so only the other checks can refuse it.
forged() {
  local old new
  if [ ! -e "$tmp/work/applied.sha256" ]; then "$@"; return; fi
  old="$(digest api/machineconfig)" && "$@" && new="$(digest api/machineconfig)" &&
    sed "s/$old/$new/" "$tmp/work/applied.sha256" >"$tmp/edited" && mv "$tmp/edited" "$tmp/work/applied.sha256"
}

# A talosctl that accepts the four documented calls, logs them and keeps the file it was sent.
# The verb named in api/talos-fail exits 1 after its effect, so an ignored exit code shows.
write_talosctl_stub() {
  cat >"$tmp/bin/talosctl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
root="$(dirname "$0")/.."
call="$*"
echo "$call" >>"$root/talos.log"
case "$call" in
  "version --client --short") verb=version; cat "$root/api/talos-version" ;;
  "--context "*" -n "*" get machineconfig v1alpha1 -o jsonpath={.spec}") verb=get; cat "$root/api/machineconfig" ;;
  "--context "*" -n "*" patch machineconfig --mode=no-reboot --patch @"*) verb=patch; cp "${call##* @}" "$root/sent" ;;
  "--context "*" -n "*" apply-config --mode=no-reboot --file "*) verb=apply-config; cp "${call##* --file }" "$root/sent" ;;
  *) : >"$root/write"; exit 1 ;;
esac
[ "$verb" != "$(<"$root/api/talos-fail")" ]
EOF
  chmod +x "$tmp/bin/talosctl"
}

# extract BLOCK: a block that is missing, repeated or unfenced leaves an empty file, which exits 0.
extract() {
  awk -v marker="<!-- block: $1 -->" '
    $0 == marker { count++; fence = NR + 1; next }
    NR == fence { if ($0 != "```bash") exit; inside = 1; next }
    inside && $0 == "```" { inside = 0; closed++; next }
    inside { print }
    END { exit !(count == 1 && closed == 1) }' "$talos/worker-disk-rollout.md" >"$tmp/blocks/$1" &&
    [ -s "$tmp/blocks/$1" ] && return
  : >"$tmp/blocks/$1"
  return 1
}

# run_block BLOCK: run it without -e from $root. Leaves status, out, err, log, talos.log and sent.
# A call for another context, node or address leaves the file stray, a printed token the file leak.
run_block() {
  local line
  status=0
  : >"$tmp/log"
  : >"$tmp/talos.log"
  rm -f "$tmp/sent"
  (cd "$root" && PATH="$tmp/bin:$PATH" "${shell[@]}" "$tmp/blocks/$1") \
    </dev/null >"$tmp/out" 2>"$tmp/err" || status=$?
  if grep -Fq "$token" "$tmp/out" "$tmp/err"; then : >"$tmp/leak"; fi
  [ "$1" != gate ] || return 0
  while IFS= read -r line; do
    in_scope "$line" || : >"$tmp/stray"
  done < <(cat "$tmp/log" "$tmp/talos.log")
}

# in_scope LINE: the logged call is one that the runbook documents, for the named node.
in_scope() {
  local kube="context=$KUBE_CONTEXT kubeconfig=$KUBECONFIG timeout="
  local proxy="get --raw /api/v1/nodes/$NODE/proxy"
  case "$1" in
    "${kube}20s version -o json") ;;
    "${kube}20s get nodes -l kubernetes.io/hostname=$NODE -o json") ;;
    "$kube"*" get node $NODE -o json") ;;
    "${kube}20s $proxy/configz" | "${kube}20s $proxy/stats/summary") ;;
    "${kube}20s get events --all-namespaces -o json") ;;
    "${kube}20s -n storage get volumes.longhorn.io -o json") ;;
    "$(pods_call)") ;;
    "--context $TALOS_CONTEXT -n $NODE_IP "[agp]*) ;;
    "version --client --short") ;;
    *) return 1 ;;
  esac
}

pods_call() {
  printf '%s' "context=$KUBE_CONTEXT kubeconfig=$KUBECONFIG timeout=20s -n ${BATCH_NAMESPACE-} get pods" \
    " -l ${BATCH_SELECTOR-} --field-selector spec.nodeName=$NODE -o json"
}

# says_ok: the last output line of a block that succeeded.
says_ok() {
  local last
  last="$(<"$tmp/out")"
  case "${last##*$'\n'}" in OK\ *) ;; *) return 1 ;; esac
}

# step BLOCK: the block exists, succeeds and ends with OK.
step() { [ -s "$tmp/blocks/$1" ] && run_block "$1" && [ "$status" -eq 0 ] && says_ok; }

# fails BLOCK: the block refuses.
fails() { run_block "$1" && [ "$status" -ne 0 ]; }

serve_node() {
  : >"$tmp/api/fail"
  : >"$tmp/api/talos-fail"
  jq --null-input --arg name "$NODE" --arg ip "$NODE_IP" '{metadata: {name: $name, uid: "uid-\($name)"},
    status: {addresses: [{type: "ExternalIP", address: "203.0.113.9"}, {type: "InternalIP", address: $ip},
      {type: "Hostname", address: $name}],
    conditions: [{type: "MemoryPressure", status: "True"}, {type: "DiskPressure", status: "False"},
      {type: "Ready", status: "True"}],
    nodeInfo: {bootID: "boot-\($name)", osImage: "Talos (v1.13.4)", kubeletVersion: "v1.35.0",
      containerRuntimeVersion: "containerd://2.1.4"}}}' >"$tmp/api/node"
}

# baseline: a new rollout record whose baseline names the live node.
baseline() {
  rm -rf "$tmp/record" && mkdir "$tmp/record" &&
    put record/baseline.json "{\"node\": {\"uid\": \"uid-$NODE\"}}"
}

records() {
  step record-prior && holds_json work/prior.json "$1" &&
    holds_json work/record.json "{node: \"$NODE\", kubeContext: \"$KUBE_CONTEXT\", uid: \"uid-$NODE\"}"
}

applies() {
  step apply && holds sent "$overlay" && [ "$(<"$tmp/talos.log")" = \
    "--context $TALOS_CONTEXT -n $NODE_IP patch machineconfig --mode=no-reboot --patch @$WORK/overlay.yaml" ]
}

seals() {
  emit "$1 | $applied" work/applied.yaml && cp "$WORK/applied.yaml" "$tmp/api/machineconfig" &&
    step record-applied && [ "$(cut -d ' ' -f 1 "$WORK/applied.sha256")" = "$(digest work/applied.yaml)" ]
}

restores() {
  local call="--context $TALOS_CONTEXT -n $NODE_IP"
  step rollback && holds sent "$1 | $restored" &&
    [ "$(<"$tmp/talos.log")" = "$call get machineconfig v1alpha1 -o jsonpath={.spec}
$call apply-config --mode=no-reboot --file $WORK/rollback.yaml" ]
}

# cycle NAME DOCS PRIOR: the whole runbook on one node.
cycle() {
  rm -rf "$WORK"
  mkdir "$WORK"
  serve_node
  baseline
  emit "$2" work/before.yaml
  check "$1: overlay holds only the six policy values" eval 'step overlay && holds work/overlay.yaml "$overlay"'
  check "$1: record-prior keeps the prior values and names the node" records "$3"
  check "$1: apply sends only the overlay" applies
  check "$1: record-applied writes the digest of config and prior values" seals "$2"
  check "$1: rollback restores the prior values and keeps everything else" restores "$2"
  check "$1: verify-restored passes after the rollback" verifies
}

verifies() {
  cp "$tmp/sent" "$tmp/api/machineconfig" && step verify-restored && [ "$(<"$tmp/talos.log")" = \
    "--context $TALOS_CONTEXT -n $NODE_IP get machineconfig v1alpha1 -o jsonpath={.spec}" ]
}

# Use the real offline Talos encoder to exercise fields it omits on patch.
check_empty_fields() {
  mkdir -p "$WORK" && serve_node && baseline &&
    talosctl gen config probe https://127.0.0.1:6443 --output-types worker --output - \
      --talos-version v1.13.4 --kubernetes-version 1.35.0 --with-docs=false --with-examples=false |
    yq 'select(.machine) | .machine += {"env": {}, "files": [], "sysctls": {}, "nodeTaints": {}}' \
      >"$WORK/before.yaml" &&
    step overlay && records '{}' && applies &&
    talosctl machineconfig patch "$WORK/before.yaml" --patch "@$WORK/overlay.yaml" >"$WORK/applied.yaml" &&
    cp "$WORK/applied.yaml" "$tmp/api/machineconfig" &&
    step record-applied && step rollback && verifies &&
    yq -e '.machine.kubelet.extraConfig == null' "$WORK/restored.yaml"
}

# ready BLOCK: the state just before BLOCK, from the finished partial cycle.
ready() {
  local block="$1" file
  case "$block" in
    record-prior) set -- prior.json record.json applied.yaml applied.sha256 ;;
    apply) set -- applied.yaml applied.sha256 ;;
    record-applied) set -- applied.sha256 ;;
    *) set -- rollback.yaml ;;
  esac
  rm -rf "$tmp/work"
  cp -R "$tmp/ready" "$tmp/work" && cp "$tmp/ready/applied.yaml" "$tmp/api/machineconfig" && serve_node &&
    baseline || return 1
  if [ "$block" = record-applied ]; then
    cp "$tmp/ready/applied.sha256" "$RECORD/applied.sha256" || return 1
  fi
  for file in "$@" current.yaml rollback.yaml restored.yaml; do rm -f "$tmp/work/$file"; done
}

accepts() { ready "$1" && step "$1"; }

# refuse_block BLOCK: BLOCK fails and leaves every file that was in WORK as it was.
refuse_block() {
  local file
  rm -rf "$tmp/kept"
  cp -R "$tmp/work" "$tmp/kept" && run_block "$1" && [ "$status" -ne 0 ] || return 1
  for file in "$tmp/kept"/*; do cmp "$file" "$tmp/work/${file##*/}" || return 1; done
}

# halts BLOCK COMMAND...: after the change, BLOCK fails with no config write, no output file and no lost file.
halts() {
  local block="$1" file
  shift
  ready "$block" && "$@" && refuse_block "$block" && [ ! -e "$tmp/sent" ] || return 1
  case "$block" in
    record-prior) set -- prior.json record.json ;;
    record-applied) set -- applied.sha256 ;;
    *) set -- rollback.yaml ;;
  esac
  for file in "$@"; do [ ! -e "$tmp/work/$file" ] || return 1; done
}

# halts_without BLOCK VARIABLE: an empty variable means no talosctl call.
halts_without() {
  ready "$1" || return 1
  local -x "$2="
  refuse_block "$1" && [ ! -s "$tmp/talos.log" ]
}

# reports_failure BLOCK VERB: a failed write is not reported as success.
reports_failure() {
  ready "$1" && put api/talos-fail "$2" && run_block "$1" && [ "$status" -ne 0 ] && [ -e "$tmp/sent" ]
}

# run_setup: source the block with unexported inputs, then print what a child process sees.
run_setup() {
  (cd "$repo" && env -u WORK PATH="$tmp/bin:$PATH" bash -c '
    names="KUBECONFIG TALOSCONFIG KUBE_CONTEXT TALOS_CONTEXT NODE NODE_IP PEAK_MIB"
    export -n $names
    . "$1" >/dev/null
    for name in $names WORK; do printenv "$name" || exit 1; done' _ "$tmp/blocks/setup")
}

setup_exports() {
  local seen work
  seen="$(run_setup)" || return 1
  work="${seen##*$'\n'}"
  [ "${seen%$'\n'*}" = "$(printf '%s\n' "$KUBECONFIG" "$TALOSCONFIG" "$KUBE_CONTEXT" "$TALOS_CONTEXT" \
    "$NODE" "$NODE_IP" "$PEAK_MIB")" ] || return 1
  case "$work/" in "$repo"/*) return 1 ;; esac
  case "$(ls -ld "$work")" in drwx------*) rmdir "$work" ;; *) return 1 ;; esac
}

setup_exports_second_set() {
  local -x KUBECONFIG="$tmp/second-kubeconfig" TALOSCONFIG="$tmp/second-talosconfig" PEAK_MIB=1
  local -x KUBE_CONTEXT=kube-two TALOS_CONTEXT=talos-two NODE=w2.lab-b NODE_IP=198.51.100.20
  setup_exports
}

setup_makes_fresh_work() {
  local one two
  one="$(run_setup)" && two="$(run_setup)" || return 1
  one="${one##*$'\n'}" two="${two##*$'\n'}"
  rmdir "$one" && [ "$one" != "$two" ] && rmdir "$two"
}

setup_rejects_empty() {
  local -x "$1="
  [ -s "$tmp/blocks/setup" ] && ! run_setup
}

# gate_block STATUS NODE PEAK_MIB FIXTURE ENDING: ENDING closes the combined output.
gate_block() {
  local -x NODE="$2" PEAK_MIB="$3"
  serve "$4" && run_block gate && [ "$status" -eq "$1" ] && reads_only "$2" || return 1
  case "$(<"$tmp/out")$(<"$tmp/err")" in *"$5") ;; *) return 1 ;; esac
}

gate_block_needs_context() {
  local -x KUBE_CONTEXT=
  serve "$exact" && run_block gate && [ "$status" -ne 0 ] && [ ! -s "$tmp/log" ]
}

# overlay_from MUTATION: run the overlay block in a root whose patch-worker.yaml is changed.
overlay_from() {
  local root="$tmp/root"
  mkdir -p "$root/cluster-home/infrastructure/talos" && rm -f "$WORK/overlay.yaml" &&
    yq --output-format=json '.' "$talos/patch-worker.yaml" |
    jq "$config $1" >"$root/cluster-home/infrastructure/talos/patch-worker.yaml" && run_block overlay
}

overlay_selects() {
  overlay_from '.machine.kubelet.extraConfig = other + {maxPods: 200, imageMinimumGCAge: "2m"}' &&
    [ "$status" -eq 0 ] && holds work/overlay.yaml '[{machine: {kubelet: {extraConfig: other}}}]'
}

overlay_rejects_missing() {
  put work/before.yaml kept &&
    overlay_from "del(.machine.kubelet.extraConfig[\"$1\"])" && [ "$status" -ne 0 ] &&
    [ ! -e "$WORK/overlay.yaml" ] && [ "$(<"$WORK/before.yaml")" = kept ]
}

# An interactive zsh runs a pasted comment as a command.
no_comments() {
  local block
  for block in $blocks; do
    [ -s "$tmp/blocks/$block" ] && ! grep -Eq '(^|[[:space:]])#' "$tmp/blocks/$block" || return 1
  done
}

blocks_in_order() {
  [ "$(sed -n 's/^<!-- block: \(.*\) -->$/\1/p' "$talos/worker-disk-rollout.md" | tr '\n' ' ')" = "$blocks " ]
}

# joined: the runbook with each continued command on one line.
joined() {
  sed -e ':a' -e '/\\$/N' -e 's/\\\n[[:space:]]*//' -e 'ta' "$talos/worker-disk-rollout.md"
}

# Covers every line, so also the prose and the fences that the test does not run.
# The client version read has no node, so only its exact form passes.
talosctl_lines_scoped() {
  local scoped='talosctl --context "\$TALOS_CONTEXT" -n "\$NODE_IP" (get|patch|apply-config) '
  local client='talosctl version --client --short($| *[|)`]| *[0-9]?>)'
  joined >"$tmp/joined" && grep -Eq "$scoped" "$tmp/joined" || return 1
  ! sed -E -e "s/$scoped//g" -e "s/$client/\1/g" "$tmp/joined" | grep -F talosctl
}

strict_subshells() {
  local block
  for block in $blocks; do
    [ "$block" = setup ] ||
      [ "$(sed -n '1p;2p;$p' "$tmp/blocks/$block")" = $'(\n  set -euo pipefail\n)' ] || return 1
  done
}

# The fences without a marker, which the test does not run.
raw_reads_go_to_work() {
  local read='get (machineconfig|mc)' kept='get (machineconfig|mc) .*[^0-9]> *"\$WORK/'
  joined | awk '/^<!-- block: / { marked = NR + 1 }
    /^ *```/ { inside = !inside; skip = (NR == marked); next }
    inside && !skip' >"$tmp/loose" && grep -Eq "$kept" "$tmp/loose" || return 1
  ! grep -E "$read" "$tmp/loose" | grep -Ev "$kept"
}

last_fence_removes_work() {
  awk '/^ *```/ { inside = !inside; if (inside) last = ""; next }
    inside { last = last $0 "\n" }
    END { printf "%s", last }' "$talos/worker-disk-rollout.md" >"$tmp/last" &&
    grep -Eq 'rm -rf (-- )?"\$(WORK|\{WORK(:\?[^}]*)?\})"' "$tmp/last"
}

rollout_blocks() {
  local block name key
  for block in $blocks; do
    check "runbook has one fenced $block block" extract "$block"
  done
  check "runbook blocks hold no comments" no_comments
  check "runbook blocks after setup are strict subshells" strict_subshells
  check "runbook has the blocks in execution order" blocks_in_order
  check "runbook scopes every talosctl line and uses only get, patch and apply-config" talosctl_lines_scoped
  check "runbook redirects every raw config read outside the blocks into WORK" raw_reads_go_to_work
  check "runbook ends with a fence that removes WORK" last_fence_removes_work

  check "setup exports its inputs and a private WORK outside the repository" setup_exports
  check "setup exports a second set of inputs" setup_exports_second_set
  check "setup makes a new WORK on each run" setup_makes_fresh_work
  for name in KUBECONFIG TALOSCONFIG KUBE_CONTEXT TALOS_CONTEXT NODE NODE_IP PEAK_MIB; do
    check "setup rejects an empty $name" setup_rejects_empty "$name"
  done

  check "gate block passes a node with room" gate_block 0 worker-07 2048 "$exact" "PASS worker-07"
  KUBE_CONTEXT=kube-two check "gate block passes another node, peak and context" \
    gate_block 0 w2.lab-b 1 "$ample" "PASS w2.lab-b"
  check "gate block refuses a node one byte short" gate_block 1 worker-07 2048 \
    "$exact | .stats.node.runtime.imageFs.availableBytes -= 1" \
    "REFUSE worker-07: imagefs available bytes below required"
  check "gate block makes no call without KUBE_CONTEXT" gate_block_needs_context

  mkdir -p "$WORK"
  check "overlay takes the six values from patch-worker.yaml and no other key" overlay_selects
  for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
    check "overlay rejects a policy without $key" overlay_rejects_missing "$key"
  done
}

rollout_inputs() {
  local block file text
  for block in record-prior apply record-applied rollback; do
    check "$block accepts the unchanged record" accepts "$block"
  done
  while read -r block file; do
    check "$block refuses an empty $file" halts "$block" forged put "$file" ""
    check "$block refuses $file without a machine document" \
      halts "$block" forged edit "$file" 'map(select(.machine | not))'
    check "$block refuses $file with two machine documents" \
      halts "$block" forged edit "$file" '. + map(select(.machine))'
  done <<<$'record-prior work/before.yaml\napply work/before.yaml\nrecord-applied work/before.yaml
record-applied work/applied.yaml\nrollback api/machineconfig'

  for block in apply record-applied rollback; do
    check "$block refuses a missing prior.json" halts "$block" drop work/prior.json
    check "$block refuses an empty prior.json" halts "$block" put work/prior.json ""
    check "$block refuses an edited prior value" \
      halts "$block" edit_json work/prior.json '.imageGCHighThresholdPercent = 86'
    check "$block refuses a prior.json that lost a false value" \
      halts "$block" edit_json work/prior.json 'del(.serializeImagePulls)'
  done
  # The digest matches here, so the shape of prior.json is the only fault.
  for text in "" '[]' '{} {}' '{"imageMinimumGCAge": "2m"}'; do
    check "rollback refuses the prior.json '$text' with a matching digest" \
      halts rollback forged put work/prior.json "$text"
  done
  check "record-applied refuses a mismatched recovery digest" halts record-applied put record/applied.sha256 changed
  check "record-applied refuses a missing recovery digest" halts record-applied drop record/applied.sha256
  check "rollback refuses a missing digest" halts rollback drop work/applied.sha256
  check "rollback refuses an empty digest" halts rollback put work/applied.sha256 ""
}

rollout_record() {
  local block name
  for block in apply rollback; do
    check "$block refuses a missing record" halts "$block" drop work/record.json
    check "$block refuses an empty record" halts "$block" put work/record.json ""
    for name in node kubeContext uid; do
      check "$block refuses a record with a longer $name" halts "$block" edit_json work/record.json ".$name += \"0\""
    done
    check "$block refuses a node that was recreated" halts "$block" edit_json api/node "$new_uid"
  done
}

# What apply may send, and to which kind of machine.
rollout_apply() {
  local key label change value
  check "apply refuses a control plane config" \
    halts apply edit work/before.yaml 'on_machine(.machine.type = "controlplane")'
  check "apply refuses a missing overlay" halts apply drop work/overlay.yaml
  check "apply refuses an empty overlay" halts apply put work/overlay.yaml ""
  for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
    value=".[0].machine.kubelet.extraConfig[\"$key\"]"
    check "apply refuses an overlay without $key" halts apply edit work/overlay.yaml "del($value)"
    check "apply refuses an overlay with another $key" halts apply edit work/overlay.yaml "$value |= ($another)"
  done
  while IFS='|' read -r label change; do
    check "apply refuses an overlay with $label" halts apply edit work/overlay.yaml "$change"
  done <<'EOF'
an install wipe|.[0].machine.install = {wipe: true}
an unrelated kubelet setting|.[0].machine.kubelet.extraConfig.maxPods = 200
a kubelet flag|.[0].machine.kubelet.extraArgs = {"max-pods": "200"}
a cluster field|.[0].cluster = {clusterName: "other"}
a second document|. + [host]
EOF
}

rollout_drift() {
  local block file key label change value
  while read -r block file; do
    while IFS='|' read -r label change; do
      check "$block refuses $label" halts "$block" edit "$file" "$change"
    done <<'EOF'
a changed machine field|(.[] | select(.machine).machine.sysctls["vm.nr_hugepages"]) = "2048"
a changed unrelated kubelet key|(.[] | select(.machine).machine.kubelet.extraConfig.maxPods) = 110
a new registry mirror|(.[] | select(.machine).machine.registries) = {mirrors: {"example.com": {}}}
a change in another document|(.[] | select(.hostname).hostname) = "synthetic-host2"
a removed document|map(select(.kind != "SyntheticConfig"))
an added document|. + [{apiVersion: "v1alpha1", kind: "AddedConfig"}]
EOF
    for key in $(jq --raw-output 'keys_unsorted[]' <<<"$want"); do
      value=".[] | select(.machine).machine.kubelet.extraConfig[\"$key\"]"
      change="($value) |= ($another)"
      check "$block refuses a config without $key" halts "$block" forged edit "$file" "del($value)"
      check "$block refuses a config with another $key" halts "$block" forged edit "$file" "$change"
      check "$block refuses an overlay with another $key" halts "$block" edit work/overlay.yaml "$change"
    done
  done <<<$'record-applied work/applied.yaml\nrollback api/machineconfig'
  check "record-applied refuses a lost registry mirror" halts record-applied edit work/before.yaml "$add_mirrors"
}

rollout_node() {
  local block name
  for block in record-prior apply rollback; do
    check "$block refuses a longer InternalIP" halts "$block" edit_json api/node "$longer_ip"
    check "$block refuses NODE_IP as an ExternalIP" halts "$block" edit_json api/node \
      '.status.addresses[].type |= ({InternalIP: "ExternalIP", ExternalIP: "InternalIP"}[.] // .)'
    check "$block refuses a node without addresses" halts "$block" edit_json api/node '.status.addresses = []'
    check "$block refuses a failed node read" halts "$block" put api/fail node
  done
  for block in apply rollback; do
    for name in TALOS_CONTEXT NODE_IP WORK; do
      check "$block makes no talosctl call without $name" halts_without "$block" "$name"
    done
  done
  check "rollback refuses a failed config read" halts rollback put api/talos-fail get
  check "apply reports a failed patch" reports_failure apply patch
  check "rollback survives a lost patch reply and lost WORK" recovers_lost_reply
  check "rollback refuses drift after a lost patch reply" recovers_lost_reply drift
  check "apply refuses a pre-existing recovery digest" halts apply put record/applied.sha256 older
  check "apply refuses a mismatched recovery file" halts apply put record/prior.json '{}'
  RECORD='' check "apply refuses an empty RECORD" halts apply true
  check "rollback reports a failed apply-config" reports_failure rollback apply-config
}

# The operator pastes the blocks into zsh, where a refusal must also stop the block.
rollout_zsh() {
  local block shell=(zsh -f)
  if ! command -v zsh >/dev/null; then
    echo "zsh not found: the zsh cases did not run" >&2
    return
  fi
  cycle "zsh" "$partial" "$partial_prior"
  for block in record-prior apply rollback; do
    check "zsh $block refuses a longer InternalIP" halts "$block" edit_json api/node "$longer_ip"
    check "zsh $block refuses a failed node read" halts "$block" put api/fail node
  done
  for block in record-prior apply rollback; do
    check "zsh $block refuses a node that was recreated" halts "$block" edit_json api/node "$new_uid"
  done
  check "zsh rollback survives a lost patch reply and lost WORK" recovers_lost_reply
  check "zsh apply refuses an existing recovery digest" halts apply put record/applied.sha256 older
  check "zsh save-record refuses a different applied.sha256" save_refuses applied.sha256
  for block in apply record-applied rollback; do
    check "zsh $block refuses an edited prior value" \
      halts "$block" edit_json work/prior.json '.imageGCHighThresholdPercent = 86'
  done
  check "zsh record-prior refuses an empty before.yaml" halts record-prior put work/before.yaml ""
  check "zsh record-applied refuses an empty applied.yaml" halts record-applied put work/applied.yaml ""
  check "zsh rollback refuses a failed config read" halts rollback put api/talos-fail get
  check "zsh rollback refuses a config that does not match the digest" \
    halts rollback edit api/machineconfig 'on_machine(.machine.sysctls = {})'
}

calls_in_scope() {
  [ -s "$tmp/ready/applied.sha256" ] && [ ! -e "$tmp/stray" ] && [ ! -e "$tmp/write" ]
}

# These two cover every run of a block, also the refused ones.
prints_no_secret() {
  [ -s "$tmp/ready/applied.sha256" ] && grep -Fq "$token" "$tmp/ready/before.yaml" && [ ! -e "$tmp/leak" ]
}

keeps_checkout() {
  [ -s "$tmp/ready/applied.sha256" ] && diff -r "$tmp/pristine" "$tmp/repo"
}

rollout() {
  # No such files: a call that misses the stubs cannot reach a cluster.
  local -x KUBECONFIG="$tmp/no-kubeconfig" TALOSCONFIG="$tmp/no-talosconfig" WORK="$tmp/work"
  local -x KUBE_CONTEXT=kube-lab TALOS_CONTEXT=talos-lab NODE=worker-07 NODE_IP=192.0.2.7 PEAK_MIB=2048
  local -x RECORD="$tmp/record" LABEL=applied SINCE=mid BATCH_NAMESPACE=batch-lab BATCH_SELECTOR=app=batch
  local -x BATCH_START=2026-01-01T09:00:00Z
  local status root="$repo" shell=(bash)
  local blocks="setup versions target observe health gate overlay read-before record-prior apply record-applied canary"
  blocks="$blocks rollback verify-restored save-record"

  mkdir -p "$tmp/blocks" "$tmp/repo/cluster-home/infrastructure/talos"
  cp "$talos/patch-worker.yaml" "$tmp/repo/cluster-home/infrastructure/talos/"
  cp -R "$tmp/repo" "$tmp/pristine"
  write_kubectl_stub
  write_talosctl_stub
  rollout_blocks
  # A copy of the repository root with the one file these blocks read, so a stray file shows.
  root="$tmp/repo"
  check "rollback works when Talos omits empty machine fields" check_empty_fields
  cycle "no prior override" "$absent" '{}'
  NODE=w2.lab-b NODE_IP=198.51.100.20 KUBE_CONTEXT=kube-two TALOS_CONTEXT=talos-two \
    cycle "six prior overrides on another node" "$full" other
  cycle "registry mirrors" "$partial | $add_mirrors" "$partial_prior"
  cycle "nonempty machine settings" "$partial"' | on_machine(.machine += {
    env: {LANG: "C"}, files: [{path: "/etc/example", content: "keep", op: "create"}],
    nodeTaints: {dedicated: "storage:NoSchedule"}})' "$partial_prior"
  cycle "some prior overrides" "$partial" "$partial_prior"
  cp -R "$WORK" "$tmp/ready"
  rollout_inputs
  rollout_record
  rollout_apply
  rollout_drift
  rollout_node
  rollout_zsh
  rollout_versions
  rollout_target
  rollout_observe
  rollout_health
  rollout_read
  rollout_baseline
  LABEL=canary rollout_canary
  rollout_verify
  rollout_save
  check "rollout calls only the documented commands for the named node" calls_in_scope
  check "rollout blocks never print the machine token" prints_no_secret
  check "rollout blocks leave the repository unchanged" keeps_checkout
}
