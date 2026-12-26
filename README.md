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

<!-- RESULT -->
