# shellcheck shell=bash
# The rollout section of worker-disk-policy.sh, which sources this file. Not a script of its own.

# Synthetic machine configs for the rollout, as jq definitions. decoy holds policy keys outside the kubelet.
config='
  def machine_doc($kubelet): {version: "v1alpha1", debug: false, machine: {type: "worker", token: "synthetic",
    kubelet: ({image: "example.com/kubelet:v1.35.0", extraMounts: [{destination: "/var/local", options: ["bind"]}]}
      + $kubelet),
    registries: {}, nodeLabels: {"node.longhorn.io/create-default-disk": "true"},
    sysctls: {"vm.nr_hugepages": "1024"}}, cluster: {clusterName: "synthetic"}};
  def host: {apiVersion: "v1alpha1", kind: "HostnameConfig", hostname: "synthetic-host"};
  def decoy: {apiVersion: "v1alpha1", kind: "SyntheticConfig",
    extraConfig: {serializeImagePulls: true, imageMaximumGCAge: "72h"}};
  def other: {imageGCHighThresholdPercent: 80, imageGCLowThresholdPercent: 70, imageMaximumGCAge: "24h",
    containerLogMaxSize: "50Mi", containerLogMaxFiles: 5, serializeImagePulls: false};
  def on_machine(f): map(if .machine then f else . end);'

# The machine document is first, in the middle and last. Two unrelated keys resemble the policy keys.
absent='[machine_doc({}), host, decoy]'
partial_prior='{imageGCHighThresholdPercent: 85, containerLogMaxFiles: 3, serializeImagePulls: false}'
partial="[host, machine_doc({extraConfig: ($partial_prior + {imageMinimumGCAge: \"2m\", maxPods: 200})}), decoy]"
full='[decoy, host, machine_doc({extraConfig: (other + {containerLogMaxWorkers: 2})})]'

# What the forward patch and the rollback leave. Talos drops an empty machine.registries.
applied='on_machine(.machine.kubelet.extraConfig += $want | del(.machine.registries))'
restored='on_machine(del(.machine.registries))'
overlay='[{machine: {kubelet: {extraConfig: $want}}}]'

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

# A talosctl that accepts the three documented calls, logs them and keeps the file it was sent.
# The verb named in api/talos-fail exits 1 after its effect, so an ignored exit code shows.
write_talosctl_stub() {
  cat >"$tmp/bin/talosctl" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
root="$(dirname "$0")/.."
call="$*"
echo "$call" >>"$root/talos.log"
case "$call" in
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
# A call for another context, node or address leaves the file stray.
run_block() {
  local line
  status=0
  : >"$tmp/log"
  : >"$tmp/talos.log"
  rm -f "$tmp/sent"
  (cd "$root" && PATH="$tmp/bin:$PATH" "${shell[@]}" "$tmp/blocks/$1") \
    </dev/null >"$tmp/out" 2>"$tmp/err" || status=$?
  [ "$1" != gate ] || return 0
  while IFS= read -r line; do
    case "$line" in
      "context=$KUBE_CONTEXT kubeconfig=$KUBECONFIG timeout="*" get node $NODE -o json") ;;
      "--context $TALOS_CONTEXT -n $NODE_IP "[agp]*) ;;
      *) : >"$tmp/stray" ;;
    esac
  done < <(cat "$tmp/log" "$tmp/talos.log")
}

# step BLOCK: the block exists and succeeds.
step() { [ -s "$tmp/blocks/$1" ] && run_block "$1" && [ "$status" -eq 0 ]; }

serve_node() {
  : >"$tmp/api/fail"
  : >"$tmp/api/talos-fail"
  jq --null-input --arg name "$NODE" --arg ip "$NODE_IP" '{metadata: {name: $name, uid: "uid-\($name)"},
    status: {addresses: [{type: "ExternalIP", address: "203.0.113.9"}, {type: "InternalIP", address: $ip},
      {type: "Hostname", address: $name}]}}' >"$tmp/api/node"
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
  emit "$2" work/before.yaml
  check "$1: overlay holds only the six policy values" eval 'step overlay && holds work/overlay.yaml "$overlay"'
  check "$1: record-prior keeps the prior values and names the node" records "$3"
  check "$1: apply sends only the overlay" applies
  check "$1: record-applied writes the digest of config and prior values" seals "$2"
  check "$1: rollback restores the prior values and keeps everything else" restores "$2"
}

# ready BLOCK: the state just before BLOCK, from the finished partial cycle.
ready() {
  local file
  case "$1" in
    record-prior) set -- prior.json record.json applied.yaml applied.sha256 ;;
    apply) set -- applied.yaml applied.sha256 ;;
    record-applied) set -- applied.sha256 ;;
    *) set -- rollback.yaml ;;
  esac
  rm -rf "$tmp/work"
  cp -R "$tmp/ready" "$tmp/work" && cp "$tmp/ready/applied.yaml" "$tmp/api/machineconfig" && serve_node || return 1
  for file in "$@" current.yaml rollback.yaml; do rm -f "$tmp/work/$file"; done
}

accepts() { ready "$1" && step "$1"; }

# halts BLOCK COMMAND...: after the change, BLOCK fails with no config write and no output file.
halts() {
  local block="$1" file
  shift
  ready "$block" && "$@" && run_block "$block" && [ "$status" -ne 0 ] && [ ! -e "$tmp/sent" ] || return 1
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
  run_block "$1" && [ "$status" -ne 0 ] && [ ! -s "$tmp/talos.log" ]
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
  overlay_from "del(.machine.kubelet.extraConfig[\"$1\"])" && [ "$status" -ne 0 ] && [ ! -e "$WORK/overlay.yaml" ]
}

# An interactive zsh runs a pasted comment as a command.
no_comments() {
  local block
  for block in $blocks; do
    [ -s "$tmp/blocks/$block" ] && ! grep -Eq '(^|[[:space:]])#' "$tmp/blocks/$block" || return 1
  done
}

# Also covers the fences that the test does not run.
talosctl_calls_scoped() {
  awk '/^ *```/ { inside = !inside; next } inside' "$talos/worker-disk-rollout.md" >"$tmp/fences" &&
    grep -Fq 'talosctl --context' "$tmp/fences" || return 1
  ! grep -E 'talosctl (-|get|patch|apply|read|version|health|dmesg|reboot|service|upgrade)' "$tmp/fences" |
    grep -Fv 'talosctl --context "$TALOS_CONTEXT" -n "$NODE_IP" '
}

rollout_blocks() {
  local block name key
  for block in $blocks; do
    check "runbook has one fenced $block block" extract "$block"
  done
  check "runbook blocks hold no comments" no_comments
  check "runbook gives every talosctl call a context and node" talosctl_calls_scoped

  check "setup exports its inputs and a private WORK outside the repository" setup_exports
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
  local block file text name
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
  check "rollback refuses a missing digest" halts rollback drop work/applied.sha256
  check "rollback refuses an empty digest" halts rollback put work/applied.sha256 ""

  check "rollback refuses a missing record" halts rollback drop work/record.json
  for name in node kubeContext uid; do
    check "rollback refuses a record with a longer $name" halts rollback edit_json work/record.json ".$name += \"0\""
  done
  check "rollback refuses a node that was recreated" halts rollback edit_json api/node '.metadata.uid = "uid-new"'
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
      change="($value) |= (if type == \"boolean\" then not elif type == \"number\" then . + 1 else \"1\" + . end)"
      check "$block refuses a config without $key" halts "$block" forged edit "$file" "del($value)"
      check "$block refuses a config with another $key" halts "$block" forged edit "$file" "$change"
      check "$block refuses an overlay with another $key" halts "$block" edit work/overlay.yaml "$change"
    done
  done <<<$'record-applied work/applied.yaml\nrollback api/machineconfig'
}

rollout_node() {
  local block name
  for block in record-prior apply rollback; do
    check "$block refuses a longer InternalIP" halts "$block" edit_json api/node \
      '(.status.addresses[] | select(.type == "InternalIP").address) += "0"'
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
  check "rollback reports a failed apply-config" reports_failure rollback apply-config
}

calls_in_scope() {
  [ -s "$tmp/ready/applied.sha256" ] && [ ! -e "$tmp/stray" ] && [ ! -e "$tmp/write" ]
}

rollout() {
  # No such files: a call that misses the stubs cannot reach a cluster.
  local -x KUBECONFIG="$tmp/no-kubeconfig" TALOSCONFIG="$tmp/no-talosconfig" WORK="$tmp/work"
  local -x KUBE_CONTEXT=kube-lab TALOS_CONTEXT=talos-lab NODE=worker-07 NODE_IP=192.0.2.7 PEAK_MIB=2048
  local status root="$repo" blocks="setup gate overlay record-prior apply record-applied rollback"
  local shell=(bash)

  mkdir -p "$tmp/blocks"
  write_kubectl_stub
  write_talosctl_stub
  rollout_blocks
  cycle "no prior override" "$absent" '{}'
  NODE=w2.lab-b NODE_IP=198.51.100.20 KUBE_CONTEXT=kube-two TALOS_CONTEXT=talos-two \
    cycle "six prior overrides on another node" "$full" other
  if command -v zsh >/dev/null; then
    shell=(zsh -f)
    cycle "zsh" "$partial" "$partial_prior"
    shell=(bash)
  else
    echo "zsh not found: the zsh cycle did not run" >&2
  fi
  cycle "some prior overrides" "$partial" "$partial_prior"
  cp -R "$WORK" "$tmp/ready"
  rollout_inputs
  rollout_drift
  rollout_node
  check "rollout calls only the documented commands for the named node" calls_in_scope
}
