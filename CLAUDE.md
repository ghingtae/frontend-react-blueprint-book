# frontend-react-blueprint-book

blueprint 책을 읽고, 구조를 직접 눌러 보며 익히는 웹

이 레포는 팀 공통 아키텍처를 쓴다. 코드를 쓰기 전에 bcode 의 mode 스킬을 읽는다.
규칙은 서비스 크기와 관계없이 같고, 예외를 두지 않는다.

## 컨텍스트

소스 루트는 `src` 다. 컨텍스트를 더하면 `archcheck.toml` 에도 더한다.

- `handbook`: 책의 글을 읽고 찾고 이동한다
- `architecture`: 언어별 폴더 구조와 계층 사이의 의존 규칙을 보여 준다

## 브랜치

- 작업은 `develop` 에서 가지를 내고 `develop` 으로 PR 을 연다. `main` 과 `develop` 에 바로 푸시하지 않는다.
- GitHub 는 PR 을 검사하지 않는다. 푸시할 때 `.githooks/pre-push` 가 구조, 타입, 테스트, 빌드를 이 컴퓨터에서 검사한다.
- 환경은 공개 사이트(`prod`) 하나다. `main` 에 합쳐도 배포되지 않는다. `main` 에 `v1.2.3` 꼴의 태그를 붙이고 `deploy-prod` 를 그 태그로 실행한다. 되돌릴 때는 예전 태그로 실행한다.
- **글은 저절로 배포된다.** bcode 의 `main` 에 글이 올라가면 `content` 워크플로가 가져와 테스트와 빌드를 하고, PR 로 `main` 에 합치고, 끝자리를 올린 버전으로 배포한다. `develop` 에는 넣지 않으므로, 버전을 낼 때 `release/` 가지에서 `main` 을 합치고 테스트를 돌린다. 글꼴 파일이 충돌하면 `scripts/subset-fonts.py` 로 다시 만든다. 테스트가 실패하거나 `main` 에 아직 배포하지 않은 코드가 있으면 멈추고 사이트는 그대로다. 고친 뒤 `content` 를 손으로 다시 실행한다. 예전 버전으로 되돌려 배포하면 글도 저절로 공개하지 않는다. 가장 높은 버전을 직접 배포하면 다시 시작한다.
- 화면 코드의 배포는 사람이 하자고 한 뒤에만 한다. 배포 순서는 `_deploy.yml` 에만 적는다.
- 급한 수정만 `main` 에서 `hotfix/` 가지를 내고, 합친 뒤 `develop` 에도 넣는다.

## 명령

- 빌드: `npm run build`. 구조를 어기면 실패한다. 검사하는 bcode 의 버전은 `package.json` 에 적은 태그다
- bcode 올리기: `npm install -D bcode@github:ghingtae/tool-rust-blueprint-bcode#v<버전>`. `package.json` 의 숫자만 바꾸면 옛 것이 그대로 남는다
- 테스트: `npm test`
- 책의 글 가져오기: `npm run content -- <blueprint 레포 경로>`. 평소에는 저절로 되고, 미리 볼 때만 쓴다. `content/` 는 여기서 고치지 않는다
- 그림 크기 다시 적기: `node scripts/figure-sizes.ts`. 글을 가져올 때는 저절로 돈다
- 파비콘 다시 그리기: `node scripts/draw-icons.mjs`
- 픽셀 글꼴 다시 만들기: `python3 scripts/subset-fonts.py <galmuri dist>`. 테스트가 빠진 글자를 알리면 돌린다. 저절로 가져올 때는 워크플로가 돌린다
- 문서: `Docs/structure.md` 는 코드에서 만든다. 손으로 고치지 않고 bcode 의 docs 스킬로 다시 만든다. `Docs/domains/` 는 업무 규칙이 바뀌면 함께 고친다
- 커밋·푸시 전 검사: 새로 받은 컴퓨터에서 한 번 켠다. `git config core.hooksPath .githooks`
- 구조 검사: `node_modules/bcode/bin/bcode check`
