#!/usr/bin/env bash
# 사이트에 함께 올릴 배포 기록 "커밋 배포번호[ held]"를 찍는다. _deploy.yml 이 배포 잠금 안에서 부르고, publish-content.sh 가 읽는다.
# held 는 사람이 예전 버전으로 되돌렸다는 표시다. 있으면 글을 저절로 공개하지 않는다.
# 되돌리는 것인지는 버전 번호가 아니라 지금 떠 있는 사이트와 견주어 안다. 기다리는 사이 다른 버전이 먼저 나갔을 수 있다.
#   SITE=<공개 주소> REPLACES=<바꾸려는 기록. 사람이 배포하면 빈 값> bash scripts/deploy-record.sh
set -euo pipefail
id="$GITHUB_RUN_ID-$GITHUB_RUN_ATTEMPT"
# 사이트의 파일 $1. 없으면(404) 빈 글이다. 답을 듣지 못한 것을 없다고 보지 않는다.
on_site() {
  local answer code
  answer=$(curl -sS --max-time 20 --retry 3 -w '\n%{http_code}' "${SITE%/}/$1?$id") || answer=$'\n000'
  code=${answer##*$'\n'}
  case "$code" in
    200)
      answer=${answer%$'\n'*}
      # 비어 있는 것은 없는 것이 아니다. 무엇이 떠 있는지 모른다.
      printf '%s\n' "${answer:-?}"
      ;;
    404) ;;
    *) echo "::error::지금 사이트를 읽지 못했습니다($1: $code). 잠시 뒤에 다시 실행합니다" >&2; return 1 ;;
  esac
}

held=""
if [ -n "$REPLACES" ]; then
  state=$(on_site deploy.txt)
  if [ "$state" != "$REPLACES" ]; then
    echo "::error::그 사이 다른 버전이 배포됐습니다(지금: $state). 덮지 않습니다" >&2
    exit 1
  fi
else
  state=$(on_site deploy.txt)
  # 기록이 생기기 전의 사이트에는 version.txt 만 있다.
  if [ -z "$state" ]; then state=$(on_site version.txt); fi
  live=${state%% *}
  if [ "$live" = "$GITHUB_SHA" ]; then
    # 같은 버전을 다시 배포하면 표시를 그대로 둔다. 되돌린 적이 없다고 분명히 적혀 있을 때만 뗀다.
    [[ "$state" =~ ^"$GITHUB_SHA"\ [0-9]+-[0-9]+$ ]] || held=" held"
  elif [ -n "$state" ] && ! git merge-base --is-ancestor "$live" "$GITHUB_SHA"; then
    held=" held"
  fi
  if [ -n "$held" ]; then
    echo "::notice::예전 버전으로 되돌리는 배포로 적습니다. 지금 사이트보다 뒤의 버전을 배포할 때까지 글을 저절로 공개하지 않습니다" >&2
  fi
fi
echo "$GITHUB_SHA $id$held"
