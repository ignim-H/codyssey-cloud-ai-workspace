# 클라우드에 내 작업 공간 만들고 AI 붙여 보기 (Codyssey 3-1)

AWS 서울 리전(`ap-northeast-2`)에 EC2 인스턴스(t3.micro, Ubuntu 24.04 LTS) 하나를 만들고,
SSH 로 들어가 웹 서버(Nginx)를 띄운 뒤, 인스턴스 안에서 AI API(Google Gemini)를 호출하고,
마지막에 만든 자원을 모두 지워 **요금이 더 나가지 않는 상태**까지 확인한 기록입니다.

> 모든 결과는 실제로 실행한 명령의 **텍스트 출력 원문**입니다. (캡처 이미지 대신 텍스트)
> 공개 저장소이므로 계정 ID 일부와 집 공인 IP 뒤 두 자리는 가렸습니다.

## 저장소 구성

| 경로 | 내용 |
| --- | --- |
| `scripts/cs_identity.sh` | CloudShell: 지금 누구(IAM 사용자)로 어느 리전에서 작업 중인지 확인 |
| `scripts/cs_import_key.sh` | CloudShell: 내 PC 에서 만든 **공개 키만** 키 페어로 가져오기 |
| `scripts/cs_create.sh` | CloudShell: 보안 그룹(22번 ← 내 IP/32) + t3.micro 인스턴스 생성 |
| `scripts/cs_describe.sh` | CloudShell: 인스턴스·EBS·보안 그룹·키 페어 식별자와 생성 시각 조회 |
| `scripts/cs_stopstart.sh` | CloudShell(보너스): 중지 → 시작, 전후 공인/사설 IP 비교 |
| `scripts/cs_cleanup.sh` | CloudShell: 종료·삭제 후 다시 조회해 남은 자원 0 확인 |
| `scripts/cs_trail.sh` | CloudShell: CloudTrail 에서 RunInstances / TerminateInstances 찾기 |
| `scripts/whoami_check.sh` | 인스턴스 안: 접속한 곳이 인스턴스인지 확인 (hostname, 메타데이터) |
| `scripts/web_setup.sh` | 인스턴스 안: Nginx 설치 → 페이지 작성 → `curl -I http://localhost` |
| `scripts/call_once.py` | 인스턴스 안: AI API 1회 호출, 상태 코드와 응답 본문 원문 출력 (키는 환경변수로만) |
| `scripts/stop_start_probe.sh` | 인스턴스 안(보너스): 재시작 전후로 남는 것/사라지는 것 비교 |
| `docs/run-log.md` | 실행 기록 (명령 + 출력 원문, 순서대로) |
| `docs/cleanup-checklist.md` | 자원표(식별자·생성 시각·과금 시작·정리 후 결과) + 정리 확인 |
| `docs/troubleshooting.md` | 실제로 겪은 문제와 해결 |

## 결과 요약

| 과제 항목 | 결과 | 근거 |
| --- | --- | --- |
| 서울 리전, IAM 사용자(3개 정책)로 콘솔·CloudShell 사용 | `arn:...:user/practice-user`, `ap-northeast-2` | run-log 1장 |
| EC2 t3.micro, Ubuntu 24.04 LTS, 키 페어 1개 | `i-08dddf289b7d8b2a3`, `codyssey-practice-key` (ed25519, 08:10:12 UTC 생성, 개인 키는 `~/.ssh`) | run-log 2~4장 |
| 키 파일 권한 제한 | 상속 제거 + 내 계정 읽기만 (`icacls /inheritance:r /grant:r CEO:R`), 열린 권한은 접속 거부되는 것까지 재현 | run-log 2·6장 |
| SSH 22 는 내 IP 만 | 내 IP `/32` 만 (통신사 공유 IP 때문에 실제 SSH 출발지 `/32` 를 확인해 추가) | run-log 4·5장, troubleshooting 2 |
| 웹 서버 | Nginx 1.24, `curl -I http://localhost` → **HTTP/1.1 200 OK** | run-log 6장 |
| 인스턴스 안 AI API 호출 | Gemini `gemini-3.5-flash-lite`, **상태 코드 200** + 응답 본문 원문 | run-log 7장 |
| 키 노출 없음 | 환경변수로만 사용(표준입력 전달), 파일·기록·로그 검색 0건 (검사 중 생긴 sudo 로그 흔적은 정리 후 재검사) | run-log 8장, troubleshooting 4 |
| 정리 + 자원표 | 인스턴스 terminated, EBS·키 페어·EIP 0, 보안 그룹 삭제 | cleanup-checklist |
| CloudTrail | `RunInstances` 08:11:59 / `TerminateInstances` 08:31:28 | run-log 11장 |
| (보너스) 중지·시작 비교 | 공인 IP `54.117.157.131` → **`52.78.158.99`**, 사설 IP·볼륨·홈 파일은 유지, `/tmp`·프로세스는 사라짐 | run-log 9장 |

## 어떻게 진행했나

```
내 PC (Windows)                         AWS 서울 리전
──────────────                          ──────────────────────────────────────────
ssh-keygen (개인 키는 여기만) ──공개 키──▶ CloudShell: import-key-pair
                                         CloudShell: 보안 그룹(22←내 IP/32) + t3.micro
ssh -i 키  ─────────────── 22/tcp ──────▶ EC2 (Ubuntu 24.04)
  └ 'bash -s' < scripts/web_setup.sh      ├ Nginx → curl -I localhost = 200
  └ printf 키 | ssh 'read -rs ...'        └ python3 call_once.py → Gemini API (HTTPS)
                                         CloudShell: 중지/시작 비교 → 정리 → CloudTrail 조회
```

- **키는 두 종류 다 밖으로 새지 않게**: SSH 개인 키는 PC 에서 만들어 공개 키만 올렸고, AI API 키는 Windows 사용자 환경변수 → SSH 표준입력 → 인스턴스 안 환경변수로만 흘렀다 (파일·명령줄·셸 기록에 없음).
- **비용**: t3.micro + gp3 8GiB, CPU 크레딧 `standard`(무제한 모드 아님), 실행 약 19분 뒤 전부 삭제.

## 왜 이렇게 골랐나

| 선택 | 이유 | 대안과 비교 |
| --- | --- | --- |
| **IAM 사용자** `practice-user` (root 아님) | 필요한 3개 권한만, 사고·유출 시 피해 범위가 작고 CloudTrail 에 사람별로 남음 | root 는 계정 전체 권한이라 일상 작업에 쓰지 않음 (run-log 1-2) |
| **Ubuntu 24.04 LTS** | 2029년까지 보안 업데이트(LTS), `apt` 로 Nginx·Python 이 바로 설치되고 자료가 가장 많음. 기본 사용자 `ubuntu` | Amazon Linux 2023 은 AWS 최적화가 장점이지만 `dnf`·패키지 이름이 달라 다른 미션(우분투 기반)과 명령이 갈림 |
| **t3.micro** | 프리 티어 대상, 2 vCPU(버스트) · 1GiB 로 Nginx + Python 한 번 호출에 충분, CPU 크레딧 `standard` 로 추가 요금 없음 | t2.micro 는 이전 세대, 더 큰 타입은 요금 |
| **Nginx** | 정적 페이지 응답이 가볍고(메모리 적음) 설정이 짧음, Ubuntu 기본 저장소 패키지, 다음 미션(3-2)의 `/health`·HTTPS 로 그대로 이어짐 | Apache 도 가능하지만 이 용도에는 더 무겁고 설정 파일이 많음 |
| **키 페어를 내 PC 에서 생성** | 개인 키가 네트워크를 타지 않음 | 콘솔에서 만들면 `.pem` 을 내려받아야 하고 다운로드 폴더 등에 사본이 남기 쉬움 |
| **Gemini API** | 무료 한도로 실습 가능, REST 한 번으로 호출 (표준 라이브러리만 사용) | — |

### OS · 웹서버: 선택 이유와 실제 명령을 한곳에

| 단계 | 선택 | 실제 명령 (run-log) | 결과 |
| --- | --- | --- | --- |
| OS | Ubuntu 24.04 LTS (Canonical 공식, 2029년까지 보안 업데이트) | `aws ec2 describe-images --owners 099720109477 --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"` → `run-instances --image-id ami-02b1f54355f068a87 --instance-type t3.micro` | `PRETTY_NAME="Ubuntu 24.04.5 LTS"` (5장) |
| 웹서버 설치 | Nginx (가볍고 설정이 짧음, Ubuntu 기본 저장소) | `sudo apt-get install -y nginx` | `nginx/1.24.0 (Ubuntu)` |
| 실행·자동 시작 | systemd 서비스 | `systemctl is-active nginx && systemctl is-enabled nginx` | `active` / `enabled` |
| 응답 확인 | localhost | `curl -I http://localhost` | **HTTP/1.1 200 OK** (6장), 재시작 후에도 200 (9장) |

## 다시 해 보려면

```bash
# CloudShell (서울)
git clone https://github.com/ignim-H/codyssey-cloud-ai-workspace && cd codyssey-cloud-ai-workspace
bash scripts/cs_identity.sh
bash scripts/cs_import_key.sh <키이름> ~/key.pub        # 내 PC 에서 만든 공개 키
bash scripts/cs_create.sh <SSH 출발지 공인 IP> <키이름>   # 출발지 IP 는 접속 후 echo $SSH_CLIENT 로 확인 가능

# 내 PC
ssh -i ~/.ssh/<키이름> ubuntu@<공인 IP> 'bash -s' < scripts/whoami_check.sh
ssh -i ~/.ssh/<키이름> ubuntu@<공인 IP> 'bash -s' < scripts/web_setup.sh
scp -i ~/.ssh/<키이름> scripts/call_once.py ubuntu@<공인 IP>:
printf '%s\n' "$AI_API_KEY" | ssh -i ~/.ssh/<키이름> ubuntu@<공인 IP> 'read -rs AI_API_KEY; export AI_API_KEY; python3 call_once.py; unset AI_API_KEY'

# 끝나면 반드시 (CloudShell)
bash scripts/cs_cleanup.sh <인스턴스ID> <키이름> <보안그룹ID>
bash scripts/cs_trail.sh <인스턴스ID>
```

