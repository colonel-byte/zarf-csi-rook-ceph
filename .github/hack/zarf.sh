#!/usr/bin/env bash

set -u
set -o pipefail

declare -a COMPONENTS=("operator" "cluster")
declare -a COMPONENTS_TYPES=("")

# Sync CSI driver images from ceph-csi-operator defaults before discovery, so that
# find-images sees explicit tags. Only writes values/upstream-operator*.yml.
./.github/hack/sync-csi-images.sh || exit 1

rm -rf .direnv/find-images
mkdir -p .direnv/find-images

echo "::debug::discovering images"
zarf dev find-images --skip-cosign .github/hack 2>/dev/null > .direnv/find-images/out.yml
for component in "${COMPONENTS[@]}"; do
  echo "::debug::component='${component}'"
  for type in "${COMPONENTS_TYPES[@]}"; do
    echo "::debug::type='${type}'"
    export yq_search=$(printf '.components[] | select(.name == "%s%s-images") | path | .[1]' "$component" "$type")
    echo "::debug::yq_search='${yq_search}'"
    export yq_index=$(yq "$yq_search" zarf.yaml)
    echo "::debug::yq_index='${yq_index}'"
    export yq_images=$(printf '(select(fi == 1) | .components[] | select(.name == "%s-chart") | .images | ... head_comment="") as $img' "$component")
    echo "::debug::yq_images='${yq_images}'"
    export yq_charts=$(printf '(select(fi == 0) | .x-charts.%s) as $cht' "$component")
    echo "::debug::yq_charts='${yq_charts}'"
    export yq_update=$(printf '(select(fi == 0) | .components[%s].images = ($img + $cht | sort_by(.name)))' "$yq_index")
    echo "::debug::yq_update='${yq_update}'"
    export yq_comments=$(printf '(select(fi == 0) | .components[%s].images[] |= (... comments=""))' "$yq_index")
    echo "::debug::yq_comments='${yq_comments}'"
    yq ea -i "$yq_images | $yq_charts | $yq_update | $yq_comments" zarf.yaml .direnv/find-images/out.yml
  done
done
