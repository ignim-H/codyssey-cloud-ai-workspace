# 정리 체크리스트 (cleanup-checklist)

실습이 끝난 뒤 만든 자원을 모두 지우고, **다시 조회해서 남은 것이 없는지** 확인했다.

- 리전: 서울 `ap-northeast-2`
- 시각: UTC. 한국 시간은 +9시간이다.
- 근거: 출력 원문은 `run-log.md`의 4장(생성), 9장(중지·시작), 10장(정리), 11장(CloudTrail)에 있다.

## 1. 자원표 (생성 방식 · 과금 시작/종료 · 정리 후 상태를 한 행에)

| 자원 | 식별자 | 생성 방식 | 생성 시각 (UTC) | 과금 시작 → 종료 (UTC) | 정리 방법 | 정리 후 재조회 결과 |
| --- | --- | --- | --- | --- | --- | --- |
| EC2 인스턴스 (t3.micro, Ubuntu 24.04) | `i-08dddf289b7d8b2a3` | **직접** (`run-instances`) | 08:11:59 (`LaunchTime`, CloudTrail `RunInstances`) | 08:11:59 → 08:28:45 중지, 08:29:03 → 08:31:28 종료 (초 단위, 중지 중엔 없음) | `terminate-instances` | `describe-instances` → **terminated**, PublicIp None |
| EBS 루트 볼륨 (gp3 8GiB) | `vol-00bc8d0c5ce98c3b3` | **동반** (인스턴스 생성 때 AMI 로 자동 생성, `DeleteOnTermination: True`) | 08:11:59.859 (`CreateTime`) | 08:11:59 → 08:31 종료와 함께 삭제 (GB-월, **중지 중에도 과금**) | 인스턴스 종료 때 자동 삭제 | `describe-volumes --volume-ids` → **InvalidVolume.NotFound**, 전체 **0** |
| 공인 IPv4 #1 | 54.117.157.131 | **동반** (기본 서브넷 자동 할당) | 08:11:59 | 08:11:59 → 08:28:45 (중지 때 반납, 시간 단위) | 중지로 반납 | 중지 중 PublicIp `null` |
| 공인 IPv4 #2 | 52.78.158.99 | **동반** (다시 시작할 때 새로 할당) | 08:29:03 | 08:29:03 → 08:31:28 (종료 때 반납) | 종료로 반납 | 종료 후 PublicIp **None**, Elastic IP **0** |
| 키 페어 (ed25519) | `codyssey-practice-key` / `key-0b9016b1d6c72e0e7` | **직접** (`import-key-pair`, 공개 키만) | 08:10:12 (`CreateTime`) | 과금 없음 | `delete-key-pair` → `Return: true` | `describe-key-pairs` **0** |
| 보안 그룹 | `codyssey-practice-sg` / `sg-0b6ef5b60f7b00ce6` | **직접** (`create-security-group`, 첫 생성 시도 때) | 08:11 | 과금 없음 | 인스턴스 종료 후 `delete-security-group` → `Return: true` | `default` 만 남음 |
| 보안 그룹 규칙 3개 | `sgr-0931c9410dc81bb37`(처음 /32), `sgr-0977bd14196f5a099`(임시 /16), `sgr-0c4730dae4e9b6f73`(실제 SSH /32) | **직접** (`authorize-security-group-ingress`) | 08:11 / 08:24 / 08:27 | 과금 없음 | 임시 /16 은 08:27 `revoke`, 나머지는 보안 그룹 삭제와 함께 | 보안 그룹 자체가 없음 |
| (참고) 기본 VPC·서브넷 | `vpc-0479715f42545fb0b` | 계정 기본값 (이번에 만들지 않음) | — | 무료 | 지우지 않음 | 그대로 |

- 인스턴스 실행 시간: 08:11:59~08:28:45(16분 46초)에 08:29:03~08:31:28(2분 25초)을 더해 **약 19분**이다.
- 이 정도 사용량은 신규 계정 크레딧 범위에 들어간다. AWS 는 2025-07-15 이후 가입한 계정에 크레딧을 주고, 무료·유료 플랜 중 하나를 고르게 한다. 실제 청구액과 플랜 종류는 1-2 표처럼 root 결제 화면에서 따로 확인한다.

## 1-1. 자원별 과금 단위 (무엇이 언제부터 어떻게 세어지나)

| 자원 | 과금 단위 | 언제부터 | 언제 멈추나 | 이번 사용량 |
| --- | --- | --- | --- | --- |
| EC2 인스턴스 (Linux) | **초 단위** (최소 60초), 실행(`running`) 중인 시간 | `running` 이 된 순간 (08:11:59) | 중지(`stopped`)·종료 시. 중지 중에는 인스턴스 요금 없음 | 16분 46초 + 2분 25초 ≈ 19분 |
| EBS gp3 볼륨 | **GB-월** (저장 용량 × 보관 시간을 초 단위로 나눠 계산) | 볼륨이 만들어진 순간 (08:11:59.859) | **볼륨을 삭제할 때만**. 인스턴스를 중지해도 계속 쌓임 | 8GiB × 약 19.5분 |
| 공인 IPv4 주소 | **시간 단위** (주소가 할당돼 있는 동안) | 인스턴스 시작과 함께 자동 할당 (08:11:59, 08:29:03) | 중지(반납)·종료 시. Elastic IP 는 인스턴스와 상관없이 해제할 때까지 | 약 19분 (두 개의 주소를 차례로) |
| 키 페어, 보안 그룹 | 없음 (무료) | — | — | — |
| CloudShell | 없음 (무료, 리전당 1GB 홈 저장소) | — | — | — |
| 바깥으로 나간 데이터 | GB 단위 (작은 양은 무료 범위) | — | — | `apt` 업데이트·API 호출 수준 |

→ **중지 ≠ 정리**: 중지하면 인스턴스 요금과 자동 공인 IP 는 멈추지만 EBS 는 계속 과금된다. 그래서 정리는 반드시 **종료(terminate)** 로 했고, `DeleteOnTermination: True` 로 볼륨까지 같이 지워졌는지 확인했다.

## 1-2. 자원 정리 vs 계정 청구 (두 가지는 따로 확인한다)

| 구분 | 무엇을 보나 | 누가 볼 수 있나 | 이번 결과 |
| --- | --- | --- | --- |
| **자원 정리** (이 문서의 범위) | 과금될 자원이 남아 있는가 (`describe-*` 재조회) | `practice-user` (EC2 권한) | 인스턴스 terminated, 볼륨·키 페어·EIP 0, 보안 그룹 삭제 → **더 이상 새로 쌓일 요금 없음** |
| **계정 청구** | 이미 쓴 19분이 얼마로 청구되는가, 크레딧으로 처리되는가, 플랜(무료/유료) | **root** 또는 결제 권한이 있는 사용자만 (`practice-user` 는 결제 권한 없음 — 일부러 주지 않음) | 결제 화면(Billing and Cost Management)에서 별도 확인할 항목. 사용 기록은 결제 화면에 반영되기까지 시간이 걸린다 |

## 1-3. 추적 기준 → 누락 없음 → 재조회 결과 (한 표)

빠뜨린 자원이 없는지는 **"만든 기록"(CloudShell 출력 + CloudTrail)과 "지금 남은 것"(재조회)을 1:1 로 맞춰** 확인했다.

| 추적 기준 (어디서 만든 것을 셌나) | 만든 자원 | 재조회 명령 | 결과 | 누락 |
| --- | --- | --- | --- | --- |
| `cs_create.sh` 출력 + CloudTrail `RunInstances` | 인스턴스 1 | `describe-instances --instance-ids` | terminated | 없음 |
| `describe-volumes --filters attachment.instance-id` | 볼륨 1 | `describe-volumes --volume-ids` / 전체 개수 | NotFound / 0 | 없음 |
| `cs_import_key.sh` 출력 | 키 페어 1 | `describe-key-pairs` 개수 | 0 | 없음 |
| `cs_create.sh` 출력 (`create-security-group`) | 보안 그룹 1 (+규칙 3) | `describe-security-groups` 이름 목록 | `default` 만 | 없음 |
| 인스턴스 출력의 `PublicIp` | 자동 공인 IP 2 (차례로) | 인스턴스 PublicIp, `describe-addresses` 개수 | None / 0 | 없음 |
| (만들지 않음) Elastic IP · 스냅샷 · AMI | 0 | `describe-addresses` | 0 | — |
| CloudTrail `lookup-events` (인스턴스 ID 기준) | Run · Stop · Start · Terminate | — | 4건 모두 `practice-user` | 기록과 일치 |

## 2. 체크리스트

- [x] 인스턴스 종료를 확인했다: `terminated`
- [x] EBS 볼륨이 남지 않았다: `DeleteOnTermination: True`, 조회 결과 NotFound, 전체 0개
- [x] 키 페어를 삭제했다: AWS 쪽은 0개. 개인 키는 내 PC `~/.ssh`에만 있고 저장소·클라우드에는 없다.
- [x] 보안 그룹을 삭제했다: `default`만 남았다.
- [x] 공인 IP와 Elastic IP가 남지 않았다: Elastic IP 0개, 인스턴스 PublicIp None
- [x] CloudTrail에 생성(`RunInstances`)과 종료(`TerminateInstances`)가 남았다. 둘 다 `practice-user`가 했다.
- [x] AI API 키가 인스턴스에 남지 않았다. 인스턴스 자체도 종료되고 볼륨까지 삭제돼서 디스크에 있던 기록은 모두 사라졌다.
- [x] 진단용으로 넓혔던 SSH 규칙(`211.234.0.0/16`)은 원인을 확인한 즉시 삭제했다. 보안 그룹도 결국 지웠다.
- [ ] (계정 단위, 실습 범위 밖) 결제 화면에서 플랜(무료/유료)과 예상 요금이 0에 가까운지 root로 확인한다.

## 3. 다음에 같은 실습을 할 때 정리 순서

1. `terminate-instances`를 하고 `wait instance-terminated`로 끝날 때까지 기다린다. 끝나기 전에 보안 그룹을 지우면 "사용 중" 오류가 난다.
2. `delete-key-pair`를 한다.
3. `delete-security-group`을 한다.
4. 다시 조회한다: 인스턴스 상태, 볼륨 개수, 키 페어 개수, 보안 그룹 목록, Elastic IP 개수.
5. 몇 분 뒤 CloudTrail에서 `RunInstances`와 `TerminateInstances`를 확인한다.

명령은 `scripts/cs_cleanup.sh`와 `scripts/cs_trail.sh`에 그대로 있다.
