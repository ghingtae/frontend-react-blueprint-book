#!/usr/bin/env bash
# 가져온 글을 PR 로 main 에 합치고, 버전 태그로 배포한다. content.yml 이 부른다.
# develop 에는 넣지 않는다. 다음 버전을 낼 때 release 브랜치에서 main 을 합쳐 화면 코드와 함께 시험한다.
# 단계마다 지금 상태를 보고 빠진 것만 한다. 중간에 멈췄으면 다시 실행하면 이어진다.
#   SITE=<공개 주소> bash scripts/publish-content.sh <글을 가져온 bcode 폴더. 이력이 있어야 한다>
set -euo pipefail
bcode="$1"
commit=$(git -C "$bcode" rev-parse HEAD)
source=${commit:0:7}
# 지금 글을 가져온 bcode 커밋을 적어 두는 파일
record=bcode-commit.txt
# 글을 가져올 때 바뀌는 자리. 이 밖의 것은 화면 코드이고 사람이 배포한다.
text=(content public/figures src/handbook/adapter/inbound/figureSizes.json src/shared/ui/fonts)
paths=("${text[@]}" "$record")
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
# 태그가 있어도 배포하지 않았거나 되돌렸을 수 있다. 사이트가 말하는 것만 믿는다. "커밋 배포번호", 사람이 예전 버전으로 되돌렸으면 뒤에 held 가 붙는다.
state=$(curl -fsS --max-time 20 "${SITE%/}/deploy.txt?$RANDOM$RANDOM") || stop "사이트의 배포 기록을 읽지 못했습니다. 이 파일이 생기기 전의 버전이 떠 있으면 최신 버전을 deploy-prod 로 직접 배포합니다"
if [[ "$state" = *" held" ]]; then
  stop "사람이 사이트를 예전 버전으로 되돌려 두었습니다. 문제를 고친 새 버전을 deploy-prod 로 직접 배포하면 다시 저절로 공개합니다"
fi
[[ "$state" =~ ^[0-9a-f]{40}\ [0-9]+-[0-9]+$ ]] || stop "사이트의 배포 기록을 알아볼 수 없습니다: $state"
live=${state%% *}
git fetch -q --tags origin main
git rev-parse -q --verify "$live^{commit}" >/dev/null || stop "사이트가 말하는 커밋을 모릅니다: $live"

# 준비하는 동안 사람이 main 에 합쳤으면 지금 가져온 글은 옛 코드에서 시험한 것이다.
if [ "$(git rev-parse HEAD)" != "$(git rev-parse FETCH_HEAD)" ]; then
  # GitHub 는 기다리는 실행을 하나만 남긴다. 이미 있으면 밀어내지 않고, 이 글이 빠질 수 있으니 실패로 알린다.
  waiting=$(gh run list --workflow content.yml --limit 50 --json status --jq 'map(select(.status != "completed" and .status != "in_progress")) | length')
  [ "$waiting" = 0 ] || stop "그 사이 main 이 바뀌었고 다른 실행이 기다리고 있습니다. 그것이 끝난 뒤에도 $source 의 글이 없으면 이 실행을 다시 돌립니다"
  gh workflow run content.yml --ref main -f commit="$commit"
  echo "그 사이 main 이 바뀌어 처음부터 다시 합니다"
  exit 0
fi

# 옛 실행을 다시 돌리면 옛 글을 가져온다. 이미 공개한 새 글을 덮지 않는다.
before=$(cat "$record") || stop "$record 가 없어 지금 글이 어느 커밋의 것인지 알 수 없습니다"
if [ "$before" != "$commit" ] && ! git -C "$bcode" merge-base --is-ancestor "$before" "$commit"; then
  # 갈라진 커밋이거나 모르는 커밋이면 어느 쪽 글이 빠질지 알 수 없다.
  git -C "$bcode" merge-base --is-ancestor "$commit" "$before" || stop "이미 공개한 글($before)과 $commit 가운데 어느 것이 더 새것인지 알 수 없습니다. bcode 의 main 에서 마지막 커밋으로 다시 실행합니다"
  echo "main 에 이미 더 새 글($before)이 있어 넘어갑니다"
  exit 0
fi

bot="41898282+github-actions[bot]@users.noreply.github.com"
# $1 까지 사람이 바꾼 글과 글꼴. 화면 코드는 아래에서 결과로 견준다. 병합 커밋은 합치면서 손으로 고친 것이 있을 때만 센다.
by_people() {
  local commits sha
  commits=$(git log --format='%H %ae' "$live..$1" | awk -v bot="$bot" '$2 != bot { print $1 }') || return 1
  for sha in $commits; do
    git diff-tree -r --cc --no-commit-id --name-only "$sha" -- "${paths[@]}" || return 1
  done
}
# 글꼴처럼 글을 가져올 때 바뀌는 파일도 사람이 고쳤으면 사람이 배포한다.
only_content_since_live() {
  local people
  people=$(by_people "$1") || stop "main 의 변경을 읽지 못했습니다"
  if ! git diff --quiet "$live" "$1" -- "${code[@]}" || [ -n "$people" ]; then
    stop "main 에 아직 공개하지 않은 사람의 변경이 있습니다. 버전 태그를 붙여 deploy-prod 로 배포한 뒤 content 를 다시 실행합니다"
  fi
}

# 글이 그대로여도 적는다. 글을 넣었다가 뺀 뒤에 옛 실행을 다시 돌리면 뺀 글이 돌아온다.
echo "$commit" >"$record"
git add -- "${paths[@]}"
others="$(git diff HEAD --name-only -- "${code[@]}")$(git ls-files --others --exclude-standard)"
[ -z "$others" ] || stop "글이 아닌 파일이 바뀌었습니다: $others"
only_content_since_live HEAD

branch="content/$source-${GITHUB_RUN_ID:-0}-${GITHUB_RUN_ATTEMPT:-0}"
release=$(git rev-parse HEAD)
if ! git diff --cached --quiet; then
  git -c user.name="github-actions[bot]" -c user.email="$bot" commit -q -m "bcode $source 의 글로 바꾼다"
  head=$(git rev-parse HEAD)
  git push -q origin "$head:refs/heads/$branch"
  url=$(gh pr create --base main --head "$branch" --title "bcode $source 의 글로 바꾼다" --body "bcode $source 의 글입니다. content 워크플로가 테스트와 빌드를 통과한 뒤 만들었습니다.")
  if ! gh pr merge "$url" --merge --match-head-commit "$head"; then
    # 다시 실행하면 새로 만들므로 남겨 두지 않는다.
    gh pr close "$url" --delete-branch || true
    stop "PR 을 합치지 못했습니다: $url"
  fi
  release=$(gh pr view "$url" --json mergeCommit --jq .mergeCommit.oid)
  git fetch -q origin main
  # 그 사이 화면 코드가 먼저 합쳐졌으면 함께 나가지 않게 멈춘다.
  only_content_since_live "$release"
fi

# 배포할 수 있는 이름(v1.2.3)의 태그 가운데 가장 높은 것
versions() { awk '/^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$/ && !found++'; }
started=""
# 커밋 번호만 바뀌었으면 배포하지 않는다.
if git diff --quiet "$live" "$release" -- "${text[@]}"; then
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
  # 그 사이 사람이 되돌렸거나 다른 버전을 배포했으면 deploy-prod 가 배포하지 않는다.
  gh workflow run deploy-prod.yml --ref "$version" -f replaces="$state"
  started=1
  echo "$version 배포를 시작했습니다" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
fi

# 공개된 것을 보고 끝낸다. 다음 실행은 그 뒤에 시작하므로 옛 글이 나중에 덮지 않는다.
published() {
  if [ "$(on_site)" = "$release" ]; then return 0; fi
  local now running
  # 사람이 같은 버전을 따로 배포하다 취소했을 수 있다. 같은 커밋의 배포가 모두 끝나야 실패를 안다.
  running=$(deploys ".headSha == \"$release\" and .status != \"completed\"") || return 1
  [ "$running" = 0 ] || return 1
  now=$(deploys "$failed") || return 1
  if [ "$now" -gt "$before" ]; then stop "$version 배포가 실패했습니다. 사이트는 옛 글 그대로입니다. 원인을 고치고 content 를 다시 실행합니다"; fi
  return 1
}
if [ -n "$started" ]; then
  until_true published
  echo "사이트가 새 글로 바뀌었습니다"
fi
