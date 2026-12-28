#!/usr/bin/env bash
# 가져온 글을 PR 로 main 에 합치고, 버전 태그로 배포하고, develop 에도 합친다. content.yml 이 부른다.
# 단계마다 지금 상태를 보고 빠진 것만 한다. 중간에 멈췄으면 다시 실행하면 이어진다.
#   SITE=<공개 주소> bash scripts/publish-content.sh <글을 가져온 bcode 커밋>
set -euo pipefail
source="$1"
# 글을 가져올 때 바뀌는 자리. 이 밖의 것은 화면 코드이고 사람이 배포한다.
paths=(content public/figures src/handbook/adapter/inbound/figureSizes.json src/shared/ui/fonts)
code=(. "${paths[@]/#/:(exclude)}")

stop() { echo "::error::$1"; exit 1; }

on_site() { curl -fsS --max-time 20 "${SITE%/}/version.txt?$RANDOM$RANDOM"; }
# 배포 가운데 조건 $1 에 맞는 것의 수
deploys() { gh run list --workflow deploy-prod.yml --limit 50 --json status,conclusion,headSha --jq "map(select($1)) | length"; }
# $1 이 될 때까지 기다린다. 배포 하나는 길어야 45분이다.
until_true() {
  for _ in $(seq 180); do
    if "$@"; then return 0; fi
    sleep "${PAUSE:-15}"
  done
  stop "배포가 끝나지 않습니다. deploy-prod 의 기록을 보고 content 를 다시 실행합니다"
}
no_deploy_running() { local running; running=$(deploys '.status != "completed"') || return 1; [ "$running" = 0 ]; }

# 도는 배포가 있으면 끝난 뒤의 사이트를 봐야 한다.
until_true no_deploy_running
# 태그가 있어도 배포하지 않았거나 되돌렸을 수 있다. 사이트가 말하는 커밋만 믿는다.
live=$(on_site) || stop "사이트의 버전을 읽지 못했습니다"
git rev-parse -q --verify "$live^{commit}" >/dev/null || stop "사이트가 말하는 커밋을 모릅니다: $live"

only_content_since_live() {
  git diff --quiet "$live" "$1" -- "${code[@]}" ||
    stop "main 에 아직 공개하지 않은 화면 코드가 있습니다. 버전 태그를 붙여 deploy-prod 로 배포한 뒤 content 를 다시 실행합니다"
}

pull_request() { # $1 대상, $2 브랜치, $3 그 브랜치의 커밋. 합친 PR 의 주소를 $url 에 둔다
  git push -q origin "$3:refs/heads/$2"
  url=$(gh pr create --base "$1" --head "$2" --title "bcode $source 의 글로 바꾼다" --body "bcode $source 의 글입니다. content 워크플로가 테스트와 빌드를 통과한 뒤 만들었습니다.")
  gh pr merge "$url" --merge --match-head-commit "$3"
}

git add -- "${paths[@]}"
others="$(git diff HEAD --name-only -- "${code[@]}")$(git ls-files --others --exclude-standard)"
[ -z "$others" ] || stop "글이 아닌 파일이 바뀌었습니다: $others"
only_content_since_live HEAD

branch="content/$source-${GITHUB_RUN_ID:-0}-${GITHUB_RUN_ATTEMPT:-0}"
release=$(git rev-parse HEAD)
if ! git diff --cached --quiet; then
  git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -q -m "bcode $source 의 글로 바꾼다"
  pull_request main "$branch" "$(git rev-parse HEAD)"
  release=$(gh pr view "$url" --json mergeCommit --jq .mergeCommit.oid)
  git fetch -q origin main
  # 그 사이 화면 코드가 먼저 합쳐졌으면 함께 나가지 않게 멈춘다.
  only_content_since_live "$release"
fi

# 배포할 수 있는 이름(v1.2.3)의 태그 가운데 가장 높은 것
versions() { awk '/^v[0-9]+\.[0-9]+\.[0-9]+$/ && !found++'; }
started=""
if git diff --quiet "$live" "$release" -- "${paths[@]}"; then
  echo "사이트의 글이 이미 최신입니다"
else
  version=$(git tag --points-at "$release" --sort=-v:refname | versions)
  if [ -z "$version" ]; then
    last=$(git tag --sort=-v:refname | versions)
    [[ "$last" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || stop "버전 태그를 읽지 못했습니다: ${last:-없음}"
    version="v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"
    git push -q origin "$release:refs/tags/$version"
  fi
  failed=".headSha == \"$release\" and .status == \"completed\" and .conclusion != \"success\""
  before=$(deploys "$failed")
  gh workflow run deploy-prod.yml --ref "$version"
  started=1
  echo "$version 배포를 시작했습니다" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
fi

git fetch -q origin develop
if ! git merge-base --is-ancestor "$release" FETCH_HEAD && ! git diff --quiet FETCH_HEAD "$release" -- "${paths[@]}"; then
  pull_request develop "$branch-develop" "$release"
fi

# 공개된 것을 보고 끝낸다. 다음 실행은 그 뒤에 시작하므로 옛 글이 나중에 덮지 않는다.
published() {
  if [ "$(on_site)" = "$release" ]; then return 0; fi
  local now
  now=$(deploys "$failed") || return 1
  if [ "$now" -gt "$before" ]; then stop "$version 배포가 실패했습니다. 사이트는 옛 글 그대로입니다. 원인을 고치고 content 를 다시 실행합니다"; fi
  return 1
}
if [ -n "$started" ]; then
  until_true published
  echo "사이트가 새 글로 바뀌었습니다"
fi
