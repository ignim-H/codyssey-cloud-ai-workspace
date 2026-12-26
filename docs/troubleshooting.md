# 트러블슈팅

이번 실습에서 **실제로 겪은 문제**와 해결 과정을 적었다. 각 항목의 출력 원문은 `run-log.md`에 있다.

## 한눈에 보기: 증상 → 원인 → 조치 → 재검사

| # | 증상 (원문 일부) | 원인 | 조치 | 재검사 결과 |
| --- | --- | --- | --- | --- |
| 1 | `AccessDeniedException ... ssm:GetParameter` | practice-user 에 SSM 권한 없음 | AMI 조회를 EC2 `describe-images` 로 (권한은 그대로) | 재실행 → 인스턴스 생성 성공 (run-log 4-2) |
| 2 | `ssh: connect to host ... port 22: Connection timed out` | 통신사 공유 IP: 브라우저 IP ≠ SSH 출발지 IP | (승인 후) 잠깐 /16 → `$SSH_CLIENT` 로 실제 IP 확인 → 그 IP/32 만 남김 | /32 만으로 SSH 성공 (run-log 5·9장) |
| 3 | `UNPROTECTED PRIVATE KEY FILE! ... bad permissions` | 키 파일을 다른 사용자도 읽을 수 있음 (재현) | `icacls /inheritance:r /grant:r 나:R` | 원래 키로 접속 성공 (run-log 5장) |
| 4 | 키 검색 결과 파일 2개·저널 1건 | 검사 명령 `sudo grep "<키>"` 가 sudo 로그에 남음 | 로그의 키를 `[REDACTED]`, 저널 회전·삭제, 검사 방식을 `grep -f <RAM 파일>` 로 | 파일 0, 저널 0 (run-log 8-2) |
| 5 | `HTTP 404 ... gemini-2.5-flash is no longer available to new users` | 모델이 신규 사용자에게 막힘 | 기본 모델 `gemini-3.5-flash-lite`, `thinkingLevel` | 200 (run-log 7장) |
| 6 | `400 ... API_KEY_INVALID` (일부러) | 틀린 키 | (재현용) 종료 코드 1 처리 | 진짜 키는 200 |
| 7 | 내 PC → `http://공인IP` 시간 초과 | 80번을 열지 않음 (의도) | 그대로 둠 (3-2 범위) | 인스턴스 안 localhost 200 |
| 8 | 한글 깨짐·curl 경로 오류·창 멈춤 | Windows 코드페이지·경로 변환·콘솔 선택 모드 | iconv, 경로 변환 켜기, Esc | 로그 정상, push 성공 |

아래 각 항목은 같은 순서(증상 → 원인/확인 → 해결 → 재검사·배운 점)로 적었다.

## 1. 인스턴스 생성이 AMI 조회에서 멈춤 (`ssm:GetParameter` AccessDenied)

```text
aws: [ERROR]: An error occurred (AccessDeniedException) when calling the GetParameter operation: User: arn:aws:iam::7755****5421:user/practice-user is not authorized to perform: ssm:GetParameter on resource: arn:aws:ssm:ap-northeast-2::parameter/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id because no identity-based policy allows the ssm:GetParameter action
```
**→ 조치**: AMI 조회를 `aws ec2 describe-images --owners 099720109477 --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"` 로 교체 (권한은 그대로), 기존 보안 그룹은 이름으로 찾아 재사용.
**→ 재검사**: 재실행 → `i-08dddf289b7d8b2a3` 생성, `wait instance-running` → `(running)`.

- **증상**: `cs_create.sh`가 보안 그룹까지만 만들고 멈췄다. 다음 오류가 났다.
  `AccessDeniedException ... practice-user is not authorized to perform: ssm:GetParameter on resource ... /aws/service/canonical/ubuntu/server/24.04/... because no identity-based policy allows the ssm:GetParameter action` (run-log 4-1)
- **원인**: 최신 Ubuntu 이미지 ID를 SSM 공개 파라미터로 찾았다. practice-user에는 과제에서 정한 EC2·CloudShell·CloudTrail 읽기 권한만 있고 SSM 권한은 없다.
- **해결**: 권한을 늘리지 않고, EC2 권한만으로 되는 `aws ec2 describe-images --owners 099720109477`(Canonical 공식 계정)로 최신 `ubuntu-noble-24.04-amd64-server-*` 이미지를 찾게 바꿨다.
  - 이미 만들어진 보안 그룹은 이름으로 찾아서 다시 쓰게 했다. 재실행해도 중복 생성 오류가 나지 않는다.
- **배운 점**: 최소 권한 사용자로 작업할 때는 스크립트가 부르는 API가 권한 안에 있는지 먼저 확인한다. 권한을 늘리는 것보다 권한 안에서 다른 방법을 찾는 게 먼저다.

## 2. SSH가 계속 `Connection timed out` (통신사 공유 IP 때문에 "내 IP"가 둘)

```text
   아직 준비 중... (12/12)
$ ssh -i ~/.ssh/codyssey-practice-key ubuntu@54.117.157.131 'bash -s' < scripts/whoami_check.sh
ssh: connect to host 54.117.157.131 port 22: Connection timed out
```
**→ 조치**: (승인 후) 22번 `211.234.0.0/16` 임시 허용 → 접속해서 `echo $SSH_CLIENT` → `211.234.x.x 60949 22` (실제 출발지) → 임시 규칙 `revoke`, 실제 출발지 `/32` 추가.
**→ 재검사**: `/32` 규칙만으로 SSH 성공 (중지 전 `06_probe_before`, 재시작 후 `06_probe_after` 모두 접속됨).

- **증상**: 인스턴스 상태 검사는 `ok/ok`였지만 내 PC에서 SSH를 12번 다시 시도해도 `ssh: connect to host 54.117.157.131 port 22: Connection timed out`이 났다.
- **확인한 것**:
  - CloudShell에서 같은 인스턴스의 22번으로 접속하면 막힌다. 내 IP만 허용했으니 정상이다. 그래서 막는 주체는 보안 그룹이다.
  - 내 PC 브라우저로 `checkip.amazonaws.com`을 열면 `211.234.x.A`이고, 이 값을 보안 그룹에 넣었다.
  - 3시간 전에 같은 노트북에서 잰 값은 `211.234.x.C`로 달랐다. 이동통신 공유 IP(CGNAT)라서 연결마다 바깥에 보이는 IP가 달라질 수 있다고 의심했다.
- **해결**:
  1. 보안 그룹을 넓히는 일이라 사용자 승인을 받았다. 그다음 22번을 통신사 대역 `211.234.0.0/16`에 **잠깐만** 열었다(규칙 설명 `temp-diagnose-carrier-nat`).
  2. 바로 접속이 됐다. 인스턴스 안에서 `echo $SSH_CLIENT`로 찍어 보니 SSH의 실제 출발지는 `211.234.x.B`이었다. 브라우저 IP `x.A`과 다르다.
  3. 임시 `/16` 규칙을 삭제하고 실제 출발지 `211.234.x.B/32`를 추가했다. 이후 SSH(중지 전 기록, 다시 시작 후 기록)는 `/32` 규칙만으로 접속됐다.
- **배운 점**: "내 IP"는 웹사이트가 보여 주는 값과 SSH가 실제로 쓰는 값이 다를 수 있다. 확인은 서버 쪽(`$SSH_CLIENT`)에서 해야 정확하다. 넓힌 규칙은 원인을 확인하면 바로 되돌린다.
  - 집처럼 고정 IP인 망에서는 이 문제가 없다. 공유 IP 망에서 오래 쓸 거라면 Session Manager처럼 포트를 열지 않는 접속 방식이 더 안전하다.

## 3. (재현) 권한이 열린 키 파일은 OpenSSH가 거부함

- **재현**: 같은 개인 키를 복사해 Windows `Users` 그룹에 읽기 권한을 준 뒤 접속했다. 다음 메시지가 나왔다.
  `Bad permissions. Try removing permissions for user: BUILTIN\\Users ... WARNING: UNPROTECTED PRIVATE KEY FILE! ... This private key will be ignored.` → `Permission denied (publickey)` (run-log 6장)
- **원인**: 다른 사용자가 읽을 수 있는 개인 키는 안전하지 않다고 보고 OpenSSH가 아예 쓰지 않는다.
- **해결**: 원래 키는 처음부터 `icacls <키> /inheritance:r /grant:r <내 계정>:R`로 상속을 끊고 내 계정 읽기만 남겨 두었다. 리눅스·맥의 `chmod 400`에 해당한다.
  - 실험용 복사본은 권한을 되돌린 뒤 즉시 삭제했다.

## 4. 키가 남았는지 검사하다가, 검사 명령이 키를 로그에 남김

```text
$ grep -rlF -- "<키 값>" ~ /tmp /etc 2>/dev/null | wc -l   # 키 값 자체로 파일 전체 검색
2
$ sudo journalctl --since -1h | grep -cF -- "<키 값>"   # 시스템 로그
1
--- 찾아보니 (키는 [KEY] 로 가림) ---
/var/log/auth.log
/var/log/journal/ec2e73eaba50aec7f1d3225da6715b83/user-1000.journal
2026-12-26T08:25:40.265134+00:00 ip-172-31-39-21 sudo:   ubuntu : PWD=/home/ubuntu ; USER=root ; COMMAND=/usr/bin/grep -rlF -- [KEY] /home /root /tmp /etc /var/log
```
**→ 조치**: `auth.log` 의 키를 `[REDACTED]` 로 치환, `journalctl --rotate` + `--vacuum-time=1s`, 검사 방식을 `grep -rlF -f /dev/shm/.k.$$` (키는 RAM 파일, 명령줄에 없음) 로 변경, 임시 파일 `shred -u`.
**→ 재검사**: `sudo grep -rlF -f <키 파일> ... | wc -l` → **0**, `journalctl | grep -cF -f <키 파일>` → **0**, `ls /dev/shm/.k.*` → **0**.

- **증상**: AI 호출 뒤 "키가 인스턴스에 남았는지" 검사했다. `~/.bash_history`와 환경변수는 깨끗했다. 그런데 키 값으로 파일 전체를 검색하니 **2개 파일**, 저널에서 **1건**이 나왔다.
- **원인**: 검색할 때 `sudo grep -rlF -- "<키>" ...`처럼 **키를 sudo 명령줄에 그대로 넣었다.** sudo는 누가 어떤 명령을 실행했는지 `/var/log/auth.log`와 systemd 저널에 기록한다. 검사 명령 자체가 키를 남긴 것이다.
  - 찾은 위치: `/var/log/auth.log`, `/var/log/journal/.../user-1000.journal`. 해당 줄은 `COMMAND=/usr/bin/grep -rlF -- [KEY] ...`였다.
- **해결**(run-log 8-2):
  1. 키를 표준입력으로 받아 RAM 위 임시 파일(`/dev/shm/.k.*`, 권한 600)에 쓰고 `grep -f <파일>`로 찾았다. 그래서 **명령줄에는 키가 나타나지 않는다.**
  2. 텍스트 로그의 키 문자열은 `[REDACTED]`로 바꿨다. 이진 저널은 회전(`journalctl --rotate`)한 뒤 지난 기록을 삭제했다(`--vacuum-time=1s`).
  3. 같은 안전한 방식으로 다시 검사했다. 결과는 **파일 0개, 저널 0건**이었다. 임시 파일은 `shred -u`로 지웠다.
  4. 검사 스크립트(`s03_ai.sh`)도 이 방식으로 고쳤다.
- **배운 점**: 비밀 값은 **명령줄 인자로 넘기지 않는다.** 명령줄은 `ps`, sudo 로그, 셸 기록에 남는다. 표준입력이나 권한이 제한된 파일로 넘긴다.
  - 사람이 직접 `export AI_API_KEY=...`를 입력했다면 `~/.bash_history`에 남는다. 그때는 다음처럼 지운다.
    - 아직 기록 파일에 쓰이기 전: `history -d <번호>`
    - 이미 쓰인 뒤: `sed -i '/AI_API_KEY=/d' ~/.bash_history` 후 `history -c`
  - 처음부터 `read -rs AI_API_KEY`(화면·기록에 남지 않음)로 받는 것이 가장 좋다. 이번 실습은 이 방식을 썼다.

## 5. `gemini-2.5-flash` 모델이 404 (신규 사용자에게 더 이상 제공 안 됨)

- **증상**: 같은 날 다른 실습(3-3)에서 `gemini-2.5-flash`를 호출하자 `HTTP 404 NOT_FOUND: This model models/gemini-2.5-flash is no longer available to new users. Please update your code to use models/gemini-3.5-flash-lite ...`가 왔다.
- **해결**: 3-1의 `call_once.py` 기본 모델을 오류 메시지가 권한 `gemini-3.5-flash-lite`로 바꿨다. 3.x 모델은 생각 설정이 `thinkingBudget`이 아니라 `thinkingLevel`이라서 `{"thinkingLevel": "minimal"}`로 맞췄다.
  - 인스턴스 안 호출 결과는 **200**이었다. 응답의 `modelVersion`도 `gemini-3.5-flash-lite`로 확인했다(run-log 7장).
  - 모델은 환경변수 `AI_MODEL`로 바꿀 수 있다.

## 6. (재현) 잘못된 키 → 400 `API_KEY_INVALID`

- 일부러 `invalid-key-for-test`로 같은 호출을 보냈다. 결과는 `[응답 상태 코드] 400`, `"reason": "API_KEY_INVALID"`였다(run-log 7장).
  - 키가 틀리면 401이 아니라 **400**이 온다. 본문의 `reason`을 봐야 원인을 알 수 있다.
  - 스크립트는 200이 아니면 종료 코드 1로 끝나게 해 두었다.

## 7. 내 PC에서 `http://<공인 IP>` 접속은 시간 초과 (정상)

- 인스턴스 안 `curl -I http://localhost`는 200이었지만, 내 PC에서 `curl http://54.117.157.131`은 `Connection timed out`(000)이었다.
- **원인**: 3-1 보안 그룹에는 **22번만** 열었다. 웹을 바깥에 공개하는 일은 다음 과제(3-2)에서 80번을 열고 한다. 의도한 결과라 그대로 두었다.

## 8. (도구) Windows에서 만난 작은 문제들

- **icacls 출력 한글이 깨짐**: Windows 명령은 한국어 콘솔 코드페이지(CP949)로 출력한다. Git Bash 로그(UTF-8)에 섞이면 깨진다. → 로그에 쓸 때 `iconv -f CP949 -t UTF-8`로 바꿨다.
- **curl이 `--data-binary @파일`을 못 읽음**: Git Bash의 경로 자동 변환을 끈 상태(`MSYS2_ARG_CONV_EXCL=*`)에서 Windows용 `curl.exe`에 `/c/Users/...` 경로를 넘겨서 생긴 문제다. → 저장소 만들기 단계에서는 자동 변환을 다시 켰다.
- **실행 창이 멈춤**: 명령 프롬프트 창 안을 클릭하면 "선택" 모드가 되어 출력이 멈추고 프로그램도 기다린다. → Esc를 누르면 다시 진행된다.
