#!/usr/bin/env bash
# 가져온 글을 PR 로 main 에 합치고, 끝자리를 올린 버전 태그로 배포하고, develop 에도 합친다. content.yml 이 부른다.
#   bash scripts/publish-content.sh <글을 가져온 bcode 커밋>
set -euo pipefail
source="$1"
# 글을 가져올 때 바뀌는 자리. 이 밖의 것은 사람이 배포한다.
paths=(content public/figures src/handbook/adapter/inbound/figureSizes.json src/shared/ui/fonts)

last=$(git tag --list 'v*' --sort=-v:refname | head -n 1)
[[ "$last" =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || { echo "::error::버전 태그를 읽지 못했습니다: ${last:-없음}"; exit 1; }
next="v${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.$((BASH_REMATCH[3] + 1))"

exclude=("${paths[@]/#/:(exclude)}")
if ! git diff --quiet "$last" HEAD -- . "${exclude[@]}"; then
  echo "::error::main 에 아직 배포하지 않은 코드가 있습니다. 버전 태그를 붙여 deploy-prod 로 배포한 뒤 content 를 다시 실행합니다"
  exit 1
fi

git add -- "${paths[@]}"
others=$(git status --porcelain | grep -v '^[AMDR]  ' || true)
[ -z "$others" ] || { echo "::error::글이 아닌 파일이 바뀌었습니다: $others"; exit 1; }

merge() { # $1 대상 브랜치
  local url
  url=$(gh pr create --base "$1" --head "$branch" --title "$title" --body "bcode $source 의 글을 가져왔습니다. content 워크플로가 테스트와 빌드를 통과한 뒤 만들었습니다.")
  gh pr merge "$url" --merge --match-head-commit "$commit"
}

if git diff --cached --quiet; then
  # 지난 실행이 합치기까지 하고 멈췄으면 배포를 잇는다.
  if git diff --quiet "$last" HEAD -- "${paths[@]}"; then echo "바뀐 글이 없습니다"; exit 0; fi
else
  title="bcode $source 의 글로 바꾼다"
  branch="content/$source-${GITHUB_RUN_ID:-0}-${GITHUB_RUN_ATTEMPT:-0}"
  git switch -q -c "$branch"
  git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" commit -q -m "$title"
  commit=$(git rev-parse HEAD)
  git push -q origin "HEAD:refs/heads/$branch"
  merge main
fi

git fetch -q origin main
git push -q origin "FETCH_HEAD:refs/tags/$next"
gh workflow run deploy-prod.yml --ref "$next"
echo "$next 배포를 시작했습니다" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"

if [ -n "${branch:-}" ]; then
  merge develop
  git push -q origin --delete "$branch"
fi
