#!/usr/bin/env bash
set -euo pipefail
name=${1:?run via run.sh}
url=${2:?missing fixture URL}
test "$(kubectl config current-context)" = "kind-$name"
test -z "$(ls -A)"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
git init -q --initial-branch=master
git config user.name Spike
git config user.email spike@example.invalid
git config core.hooksPath /dev/null
k() { kubectl -n flux-system "$@"; }
ks=kustomizations.kustomize.toolkit.fluxcd.io
root=flux-system
extras=flux-system-extras

# These are Kustomize file lists. A Flux Kustomization is a different object.
list() {
  local dir=$1
  shift
  mkdir -p "$dir"
  {
    echo 'apiVersion: kustomize.config.k8s.io/v1beta1'
    echo 'kind: Kustomization'
    echo 'resources:'
    printf '  - %s\n' "$@"
  } >"$dir/kustomization.yaml"
}
owner() {
  cat <<EOF
apiVersion: kustomize.toolkit.fluxcd.io/v1
kind: Kustomization
metadata: {name: $1, namespace: flux-system}
spec:
  interval: 5s
  retryInterval: 5s
  path: ./$2
  prune: $3
  sourceRef: {kind: GitRepository, name: flux-system}
EOF
  if [[ -n ${4:-} ]]; then echo "  dependsOn: [{name: $4}]"; fi
  if [[ ${5:-} == vars ]]; then
    echo '  postBuild: {substituteFrom: [{kind: Secret, name: cluster-secret-vars}]}'
  fi
}
app() {
  cat >"operations/apps/$1/object.yaml" <<EOF
apiVersion: v1
kind: ConfigMap
metadata: {name: $1, namespace: flux-system}
data: {value: '$2'}
EOF
}
vars() {
  cat >"$1/extras/vars.yaml" <<EOF
apiVersion: v1
kind: Secret
metadata: {name: cluster-secret-vars, namespace: flux-system}
stringData: {SECRET_BASE: baseline${2:+, SECRET_X: paired}}
EOF
}
publish() {
  git add .
  git commit -qm "$1"
  rev=master@sha1:$(git rev-parse HEAD)
  git bundle create - master | docker exec -i "$name-git" sh -ec '
    cat >/tmp/change.bundle
    git -C /tmp/fixture.git fetch -q /tmp/change.bundle master:refs/heads/master
  '
  echo "$1  $rev"
}
until_status() {
  local object=$1 expression=$2 result deadline=$((SECONDS + 150))
  while (( SECONDS < deadline )); do
    result=$(k get "$ks" "$object" --ignore-not-found -o json)
    if [[ -n $result ]] && jq -e --arg rev "$rev" "$expression" <<<"$result" >/dev/null; then return; fi
    sleep 2
  done
  k get "$ks" "$object" -o json | jq '.status'
  return 1
}
ready() {
  for object in "$@"; do
    until_status "$object" '.metadata.generation as $gen | .status.lastAppliedRevision == $rev and
      any(.status.conditions[]?; .type == "Ready" and .status == "True" and .observedGeneration == $gen)'
  done
}
uids() {
  k get "gitrepository/$root" "$ks/$root" "$ks/$extras" "$ks/child" \
    secret/cluster-secret-vars configmap/one configmap/two configmap/three -o json |
    jq -r '.items[] | [.kind, .metadata.name, .metadata.uid] | @tsv' | sort
}
check_uids() { uids >../after; diff -u ../before ../after; }
inventory() {
  k get "$ks" "$1" -o json | jq -r '.status.inventory.entries[].id' | sort
}

list operations bootstrap apps
list operations/bootstrap source.yaml root.yaml extras.yaml
list operations/apps one two three
for id in one two three; do
  list "operations/apps/$id" object.yaml
  app "$id" baseline
done
app one '${SECRET_BASE}'
bootstrap=operations/bootstrap
mkdir -p "$bootstrap/extras"
vars "$bootstrap"
cat >"$bootstrap/source.yaml" <<EOF
apiVersion: source.toolkit.fluxcd.io/v1
kind: GitRepository
metadata: {name: flux-system, namespace: flux-system}
spec: {interval: 5s, ref: {branch: master}, url: '$url'}
EOF
owner "$root" operations true '' vars >"$bootstrap/root.yaml"
owner "$extras" "$bootstrap/extras" true "$root" >"$bootstrap/extras.yaml"
list operations/apps/three object.yaml child.yaml
owner child operations/apps/three true "$extras" >operations/apps/three/child.yaml
publish 'Established layout'
k create secret generic cluster-secret-vars --from-literal=SECRET_BASE=baseline
k apply -f "$bootstrap/source.yaml" -f "$bootstrap/root.yaml"
ready "$root" "$extras" child
uids >../before
inventory "$root" | grep -Fx flux-system_three__ConfigMap
inventory child | grep -Fx flux-system_three__ConfigMap
inventory child | grep -Fx flux-system_child_kustomize.toolkit.fluxcd.io_Kustomization

vars "$bootstrap" new
app one '${SECRET_X}'
publish 'Add a key and its consumer'
until_status "$root" '.status.lastAttemptedRevision == $rev and any(.status.conditions[]?;
  .type == "Ready" and .status == "False" and (.message | contains("SECRET_X")))'
until_status "$extras" 'any(.status.conditions[]?; .type == "Ready" and .reason == "DependencyNotReady")'
test -z "$(k get secret cluster-secret-vars -o jsonpath='{.data.SECRET_X}')"
test "$(k get cm one -o jsonpath='{.data.value}')" = baseline
echo 'Old layout stalled: root is missing SECRET_X and extras waits for root.'

vars "$bootstrap"
app one '${SECRET_BASE}'
owner "$root" operations false '' vars >"$bootstrap/root.yaml"
owner child operations/apps/three false "$extras" >operations/apps/three/child.yaml
publish 'Withdraw the blocked pair and disable pruning on both losing owners'
ready "$root" "$extras" child
test "$(k get "$ks" "$root" -o jsonpath='{.spec.prune}')" = false
test "$(k get "$ks" child -o jsonpath='{.spec.prune}')" = false
check_uids

mv "$bootstrap" flux
mv operations/apps/three/child.yaml flux/
list operations/apps/three object.yaml
owner "$root" flux false >flux/root.yaml
owner "$extras" flux/extras true "$root" >flux/extras.yaml
owner apps operations/apps true "$extras" vars >flux/apps.yaml
list flux source.yaml root.yaml extras.yaml apps.yaml child.yaml
list operations ../flux
list operations/apps one two
publish 'Switch the self-managed root using the old path as a bridge'
ready "$root" "$extras" apps child
test "$(k get "$ks" "$root" -o jsonpath='{.spec.path}')" = ./flux
check_uids
root_inventory=$(inventory "$root")
for id in one two three; do
  if grep -Fqx "flux-system_${id}__ConfigMap" <<<"$root_inventory"; then exit 1; fi
done
test "$(inventory child)" = flux-system_three__ConfigMap
test "$(inventory apps)" = "$(printf '%s\n' flux-system_{one,two}__ConfigMap)"
test -z "$(k get "$ks" "$root" -o jsonpath='{.spec.postBuild}')"

rm operations/kustomization.yaml
owner "$root" flux true >flux/root.yaml
owner child operations/apps/three true "$extras" >flux/child.yaml
publish 'Restore pruning after ownership moves'
ready "$root" "$extras" apps child
test "$(k get "$ks" "$root" -o jsonpath='{.spec.prune}')" = true
test "$(k get "$ks" child -o jsonpath='{.spec.prune}')" = true
check_uids
vars flux new
app one '${SECRET_X}'
publish 'Replay the key and consumer together'
ready "$root" "$extras" apps child
check_uids
test "$(k get cm one -o jsonpath='{.data.value}')" = paired
test "$(k get secret cluster-secret-vars -o jsonpath='{.data.SECRET_X}')" = cGFpcmVk
for object in "$root" "$extras" apps child; do
  inventory "$object" >"../inventory-$object"
  echo "$object owns $(paste -sd ' ' "../inventory-$object")"
done
test -z "$(cat ../inventory-* | sort | uniq -d)"
test "$(inventory apps)" = "$(printf '%s\n' flux-system_{one,two}__ConfigMap)"
test "$(inventory child)" = flux-system_three__ConfigMap
cat ../after
echo 'PASS: paired value applied, all eight original UIDs survived, final inventories are disjoint.'
