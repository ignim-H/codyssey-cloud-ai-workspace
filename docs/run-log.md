# 실행 기록 (run-log)

- 실행일: 2026-12-26 (KST, 로그 시각은 대부분 UTC)
- 리전: 서울 `ap-northeast-2` · 작업 계정: IAM 사용자 `practice-user` (AmazonEC2FullAccess, AWSCloudShellFullAccess, AWSCloudTrail_ReadOnlyAccess)
- 내 PC: Windows 노트북(`DESKTOP-0CC0OQH`), Windows OpenSSH 9.5, Git Bash
- 모든 블록은 **실제로 실행한 명령의 출력 원문**이다. 공개 저장소이므로 계정 ID 가운데 4자리(`7755****5421`)와 집 공인 IP 뒤 두 자리(`211.234.x.x`)만 가렸다.
- AWS 쪽 명령은 CloudShell 에서 `scripts/cs_*.sh` 로, 인스턴스 쪽 명령은 내 PC 에서 `ssh ... 'bash -s' < scripts/*.sh` 로 실행했다.

## 0. 시간 순서 요약

| 시각 (UTC) | 한 일 | 결과 |
| --- | --- | --- |
| 06:32 | 내 PC 에서 키 쌍 생성 (`ssh-keygen -t ed25519`), 개인 키 권한 제한 | 개인 키는 PC 에만 |
| 08:10:12 | CloudShell: 공개 키만 키 페어로 가져오기 | `key-0b9016b1d6c72e0e7` |
| 08:11 | 보안 그룹(22 ← 내 IP/32) + t3.micro 생성 → **첫 시도 실패**(SSM 권한) → 수정 후 재실행 | `i-08dddf289b7d8b2a3` |
| 08:13~08:24 | 내 PC → SSH 접속 **시간 초과** → 원인(통신사 공유 IP) 확인 → 규칙 보정 | 접속 성공 |
| 08:24:55 | Nginx 설치, `curl -I http://localhost` | **HTTP/1.1 200 OK** |
| 08:25 | 인스턴스 안에서 Gemini API 호출 (키는 표준입력 → 환경변수) | **상태 코드 200** |
| 08:25~08:27 | 키 흔적 검사 → 검사 명령이 sudo 로그에 키를 남긴 것 발견 → 정리·재검사 | 0건 |
| 08:28~08:30 | (보너스) 중지 → 시작 비교 | 공인 IP 변경 |
| 08:31:28 | 종료·키 페어·보안 그룹 삭제 → 다시 조회 | 남은 자원 0 |
| 08:33 | CloudTrail 조회 | Run/Stop/Start/Terminate 4건 |

## 1. 지금 누구로, 어느 리전에서 작업하는지 (CloudShell)

```text
$ aws sts get-caller-identity
{
    "UserId": "AIDA3JEGYXCO4XSU77RE5",
    "Account": "7755****5421",
    "Arn": "arn:aws:iam::7755****5421:user/practice-user"
}
$ echo $AWS_REGION
ap-northeast-2
```

### 1-1. 접속 증빙 한눈에 보기 (IAM · SSH · 키)

| 무엇 | 값 | 근거 |
| --- | --- | --- |
| 작업 계정 | IAM 사용자 `practice-user` (`arn:aws:iam::7755****5421:user/practice-user`) | 1장 `get-caller-identity` |
| 리전 | `ap-northeast-2` (서울) | 1장 `$AWS_REGION` |
| 키 페어 | `codyssey-practice-key` (`key-0b9016b1d6c72e0e7`, ed25519, 2026-12-26 08:10:12 UTC) | 3장 |
| 개인 키 위치 · 분실 영향 | 내 PC `~/.ssh/codyssey-practice-key` (내 계정 읽기만) — AWS 에는 공개 키만 있어 **잃어버리면 다시 받을 수 없고 그 키로는 SSH 불가** | 2장 `icacls`, 2-1 |
| SSH 접속 | `ssh -i ~/.ssh/codyssey-practice-key ubuntu@54.117.157.131` → `hostname = ip-172-31-39-21`, instance-id `i-08dddf289b7d8b2a3` | 5장 |
| 누가 만들고 지웠나 | CloudTrail `RunInstances` / `TerminateInstances` 모두 `practice-user` | 11장 |

### 1-2. 전환 전후: 어떤 계정으로 무엇을 했나

| 시점 | 계정 | 한 일 | 근거 |
| --- | --- | --- | --- |
| 전환 전 (계정 관리) | root (`IGNIM`, 계정 소유자) | 계정 생성(12-24), root MFA 설정(`mfa/codyssey-ignim`), IAM 사용자 `practice-user` 생성·정책 3개 연결(12-24 17:27 KST), practice-user 비밀번호 재설정(12-26 16:32 KST) | IAM 콘솔 (실습 범위 밖 준비) |
| 전환 후 (실습 전체) | IAM `practice-user` | CloudShell 접속, 키 페어 가져오기, 보안 그룹·인스턴스 생성, 중지·시작, 종료·삭제, CloudTrail 조회 | 1장 `get-caller-identity` = `user/practice-user`, 11장 CloudTrail `User = practice-user` |
| 결제·플랜 확인 | root 만 가능 | practice-user 에는 결제 권한을 주지 않음 | cleanup-checklist 1-2 |

### 1-3. 왜 root 가 아니라 IAM 사용자로 바꿔서 작업했나

계정을 처음 만들 때 받은 **root 사용자**로도 EC2 를 만들 수는 있다. 그래도 root 는 MFA 설정·IAM 사용자 생성·결제 확인 같은 **계정 관리에만** 쓰고, 실습은 IAM 사용자 `practice-user` 로 전환해서 했다. 이유는 다음과 같다.

| 기준 | root 사용자 | IAM 사용자 `practice-user` |
| --- | --- | --- |
| 권한 범위 | 계정의 **모든 것** (결제, 계정 해지, 모든 서비스). IAM 정책으로 줄일 수 없음 | 과제에 필요한 3개만: `AmazonEC2FullAccess`, `AWSCloudShellFullAccess`, `AWSCloudTrail_ReadOnlyAccess` |
| 실수했을 때 피해 | 잘못된 명령 하나가 계정 전체(결제·다른 자원)에 영향 | EC2 범위 안에서만 영향. IAM·결제·S3 등은 애초에 못 건드림 |
| 자격 증명이 새면 | 계정을 통째로 빼앗김 (비밀번호·MFA 변경, 결제 수단 악용) | 그 사용자만 비활성화·비밀번호 재설정하면 끝. root 로 즉시 회수 가능 |
| 기록(추적) | 기록은 남지만 "root 가 했다"만 보임 | CloudTrail 에 **`practice-user` 가 했다**고 남아, 사람·용도별로 구분 가능 (11장) |
| AWS 권장 | 일상 작업에 쓰지 말 것 (계정 수준 작업 전용) | 일상 작업은 최소 권한 IAM 신원으로 |

실제로 이번 실습에서 그 효과를 봤다: `practice-user` 에는 SSM 권한이 없어서 AMI 조회가 막혔고(4-1), **권한을 늘리지 않고** EC2 권한 안의 다른 방법(`describe-images`)으로 해결했다. root 였다면 아무 경고 없이 넘어갔을 것이다. 반대로 IAM 사용자로는 결제 화면을 볼 수 없어서, 계정 단위 청구 확인은 root 로 따로 해야 한다는 경계도 분명해졌다 (`cleanup-checklist.md` 1-2).

## 2. 키 쌍: 내 PC 에서 만들고 권한 제한 (내 PC, Git Bash)

AWS 콘솔에서 키를 만들어 `.pem` 을 내려받는 대신, **내 PC 에서 직접 만들고 공개 키만 AWS 에 올렸다.** 개인 키가 네트워크를 한 번도 타지 않는다.

```text
$ /c/Windows/System32/OpenSSH/ssh.exe -V
OpenSSH_for_Windows_9.5p1, LibreSSL 3.8.2
(exit 0)

$ /c/Windows/System32/OpenSSH/ssh-keygen.exe -t ed25519 -N  -C codyssey-3-1 2026-12-26 -f C:\Users\CEO\.ssh\codyssey-practice-key
Generating public/private ed25519 key pair.
Your identification has been saved in C:\Users\CEO\.ssh\codyssey-practice-key
Your public key has been saved in C:\Users\CEO\.ssh\codyssey-practice-key.pub
The key fingerprint is:
SHA256:sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q codyssey-3-1 2026-12-26
The key's randomart image is:
+--[ED25519 256]--+
|    . .... . oo +|
|     =    . + E=*|
|  . + =    o & *=|
|   o o +  o B *.=|
|      o S  B o o+|
|     .    o B  . |
|           = .   |
|            +    |
|          .o     |
+----[SHA256]-----+
(exit 0)

[제한 전]
$ icacls.exe C:\Users\CEO\.ssh\codyssey-practice-key
C:\Users\CEO\.ssh\codyssey-practice-key BUILTIN\Administrators:(F)
                                        NT AUTHORITY\SYSTEM:(F)
                                        DESKTOP-0CC0OQH\CEO:(M)

1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
(exit 0)

$ icacls.exe C:\Users\CEO\.ssh\codyssey-practice-key /inheritance:r /grant:r CEO:R
처리된 파일: C:\Users\CEO\.ssh\codyssey-practice-key
1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
(exit 0)

[제한 후]
$ icacls.exe C:\Users\CEO\.ssh\codyssey-practice-key
C:\Users\CEO\.ssh\codyssey-practice-key BUILTIN\Administrators:(F)
                                        NT AUTHORITY\SYSTEM:(F)
                                        DESKTOP-0CC0OQH\CEO:(R)

1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
(exit 0)

키 이름     : codyssey-practice-key
개인 키 위치: ~/.ssh/codyssey-practice-key   (Windows: %USERPROFILE%\.ssh\codyssey-practice-key, 저장소·클라우드에 올리지 않음)
공개 키 위치: ~/.ssh/codyssey-practice-key.pub (AWS 에 가져오기(import)할 것)
생성 시각   : 2026-12-26 15:32:44 +09:00
$ /c/Windows/System32/OpenSSH/ssh-keygen.exe -lf C:\Users\CEO\.ssh\codyssey-practice-key.pub
256 SHA256:sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q codyssey-3-1 2026-12-26 (ED25519)
(exit 0)
```

- 키 이름 `codyssey-practice-key`, 위치 `~/.ssh/codyssey-practice-key`, 생성 시각 2026-12-26 15:32:44 +09:00
- 권한: 상속 제거 후 내 계정(`CEO`)은 **읽기(R)만**. SYSTEM·Administrators 는 Windows 기본 관리 계정이라 OpenSSH 가 허용한다. (권한이 열린 키로 접속하면 어떻게 되는지는 6장에서 직접 재현)

### 2-1. 개인 키를 잃어버리면 어떻게 되나

> **한 줄 요약**: 개인 키는 내 PC `~/.ssh/codyssey-practice-key` 에만 있고 AWS 는 공개 키만 갖고 있으므로, **이 파일을 잃으면 복구할 수 없고 이 인스턴스에 SSH 로 다시 들어갈 수 없다** (다른 접속 수단을 미리 준비하지 않았다면 볼륨을 옮겨 고치거나 새로 만들어야 함).

- **AWS 는 공개 키만 갖고 있다.** 키 페어를 만들 때(또는 가져올 때) AWS 에 저장되는 것은 공개 키뿐이고, 개인 키는 **다시 내려받거나 복구할 방법이 없다.** 이번처럼 내 PC 에서 만든 경우 개인 키 사본은 `~/.ssh/codyssey-practice-key` 하나뿐이다.
- **잃어버리면 그 키로는 영영 SSH 접속이 안 된다.** 인스턴스의 `~/.ssh/authorized_keys` 에는 공개 키가 들어 있고, SSH 는 짝이 되는 개인 키로 서명해야만 들여보낸다. 같은 이름으로 새 키를 만들어도 짝이 다르므로 접속이 거부된다 (`Permission denied (publickey)`, 6장 실험과 같은 결과).
- AWS 콘솔에서 키 페어를 지우거나 새로 만들어도 **이미 실행 중인 인스턴스의 `authorized_keys` 는 바뀌지 않는다** (키는 처음 부팅할 때 한 번 복사됨).
- 다시 들어가는 방법 (모두 미리 준비가 필요하거나 번거롭다):

| 방법 | 조건 | 이번 실습에서 |
| --- | --- | --- |
| EC2 Instance Connect | 인스턴스에 패키지가 있고, 22번이 Instance Connect 주소 대역에 열려 있어야 함 | 22번을 내 IP 만 열어서 불가 |
| Systems Manager Session Manager | 인스턴스에 SSM 에이전트 + IAM 역할(인스턴스 프로파일) 필요 | 역할을 붙이지 않아 불가 |
| 루트 볼륨 옮겨 고치기 | 인스턴스 중지 → 루트 EBS 분리 → 다른 인스턴스에 붙여 `authorized_keys` 에 새 공개 키 추가 → 되돌려 붙이고 시작 | 가능하지만 중지·재시작으로 공인 IP 도 바뀜 (9장) |
| 새 인스턴스로 다시 만들기 | 데이터가 중요하지 않을 때 (또는 AMI/스냅샷 후 새 키로 시작) | 실습 서버라 이게 가장 빠름 |

- **반대로 개인 키가 새면** (남에게 보이거나 저장소에 올라가면): 그 키를 가진 사람은 보안 그룹이 허용하는 곳에서 접속할 수 있다. AWS 키 페어 삭제만으로는 막히지 않으므로, 인스턴스의 `authorized_keys` 에서 그 공개 키 줄을 지우고 새 키로 바꿔야 한다. 그래서 개인 키는 권한을 내 계정 읽기만으로 막고, `.gitignore` 로 저장소에 올라가지 않게 했다 (`*-key`, `*.pem`).
- 실습이 끝난 지금은 인스턴스·키 페어가 모두 삭제돼 이 키로 들어갈 서버가 없다. 개인 키 파일은 다음 실습 전에 지우거나 새로 만들어 쓴다.

## 3. 공개 키 가져오기 (CloudShell)

```text
$ aws ec2 import-key-pair --key-name codyssey-practice-key --public-key-material fileb:///home/cloudshell-user/key.pub
{
    "KeyName": "codyssey-practice-key",
    "KeyPairId": "key-0b9016b1d6c72e0e7",
    "KeyFingerprint": "sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q="
}
$ aws ec2 describe-key-pairs --key-names codyssey-practice-key
{
    "KeyName": "codyssey-practice-key",
    "KeyPairId": "key-0b9016b1d6c72e0e7",
    "KeyType": "ed25519",
    "CreateTime": "2026-12-26T08:10:12.024000+00:00"
}
```

지문 `sAZyPfBS1d3iGtPl2PVx3S7B2nTJvFsnIeu8lCmvR1Q` 이 2장의 `ssh-keygen -lf` 결과와 같다 → 같은 키다.

## 4. 보안 그룹 + 인스턴스 생성 (CloudShell)

### 4-1. 첫 시도: AMI 조회에서 권한 오류 (보안 그룹만 만들어지고 멈춤)

```text
$ aws ec2 create-security-group --group-name codyssey-practice-sg --vpc-id vpc-0479715f42545fb0b ...
sg-0b6ef5b60f7b00ce6
$ aws ec2 authorize-security-group-ingress --group-id sg-0b6ef5b60f7b00ce6 --protocol tcp --port 22 --cidr 211.234.x.x/32
-------------------------------------------------------
|            AuthorizeSecurityGroupIngress            |
+-------------------+-------------------------+-------+
|       Cidr        |           Id            | Port  |
+-------------------+-------------------------+-------+
|  211.234.x.x/32 |  sgr-0931c9410dc81bb37  |  22   |
+-------------------+-------------------------+-------+

aws: [ERROR]: An error occurred (AccessDeniedException) when calling the GetParameter operation: User: arn:aws:iam::7755****5421:user/practice-user is not authorized to perform: ssm:GetParameter on resource: arn:aws:ssm:ap-northeast-2::parameter/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id because no identity-based policy allows the ssm:GetParameter action
```

→ `troubleshooting.md` 1번. Ubuntu 이미지 ID 를 SSM 공개 파라미터 대신 EC2 `describe-images`(Canonical 소유자 `099720109477`)로 찾도록 고치고, 이미 만든 보안 그룹은 다시 쓰게 해서 재실행했다.

### 4-2. 재실행: t3.micro · Ubuntu 24.04 LTS · gp3 8GiB · CPU 크레딧 standard

```text
(보안 그룹 codyssey-practice-sg = sg-0b6ef5b60f7b00ce6 이미 있음 - 다시 사용)
$ aws ec2 describe-images --owners 099720109477 --filters name=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*  (최신 1개)
{
    "ImageId": "ami-02b1f54355f068a87",
    "Name": "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-20261218",
    "Owner": "099720109477",
    "Created": "2026-12-18T12:53:48.000Z"
}
$ aws ec2 run-instances --image-id ami-02b1f54355f068a87 (Ubuntu 24.04 LTS) --instance-type t3.micro --key-name codyssey-practice-key --security-group-ids sg-0b6ef5b60f7b00ce6 \
    --block-device-mappings 8GiB gp3 --credit-specification CpuCredits=standard --tag Name=codyssey-practice
i-08dddf289b7d8b2a3
$ aws ec2 wait instance-running --instance-ids i-08dddf289b7d8b2a3
(running)
$ aws ec2 describe-instances --instance-ids i-08dddf289b7d8b2a3
{
    "InstanceId": "i-08dddf289b7d8b2a3",
    "State": "running",
    "Type": "t3.micro",
    "LaunchTime": "2026-12-26T08:11:59+00:00",
    "AZ": "ap-northeast-2c",
    "PublicIp": "54.117.157.131",
    "PrivateIp": "172.31.39.21",
    "KeyName": "codyssey-practice-key",
    "ImageId": "ami-02b1f54355f068a87",
    "CpuCredits": {
        "CoreCount": 1,
        "ThreadsPerCore": 2
    }
}
CpuCredits (unlimited 여부): standard
$ aws ec2 describe-volumes --filters Name=attachment.instance-id,Values=i-08dddf289b7d8b2a3
-------------------------------------------------------------
|                      DescribeVolumes                      |
+----------------------+------------------------------------+
|  CreateTime          |  2026-12-26T08:11:59.859000+00:00  |
|  DeleteOnTermination |  True                              |
|  Size                |  8                                 |
|  Type                |  gp3                               |
|  VolumeId            |  vol-00bc8d0c5ce98c3b3             |
+----------------------+------------------------------------+
```

```text
$ aws ec2 describe-security-groups --group-ids sg-0b6ef5b60f7b00ce6
{
    "GroupId": "sg-0b6ef5b60f7b00ce6",
    "GroupName": "codyssey-practice-sg",
    "Inbound": [
        {
            "Port": 22,
            "Proto": "tcp",
            "From": [
                "211.234.x.x/32"
            ]
        }
    ]
}
$ aws ec2 describe-security-group-rules --filters Name=group-id,Values=sg-0b6ef5b60f7b00ce6  (인바운드만)
-------------------------------------------------------
|             DescribeSecurityGroupRules              |
+-------------------+-------+-------------------------+
|       Cidr        | Port  |         RuleId          |
+-------------------+-------+-------------------------+
|  211.234.x.x/32 |  22   |  sgr-0931c9410dc81bb37  |
+-------------------+-------+-------------------------+
$ aws ec2 describe-key-pairs --key-names codyssey-practice-key
{
    "KeyName": "codyssey-practice-key",
    "KeyPairId": "key-0b9016b1d6c72e0e7",
    "KeyType": "ed25519",
    "CreateTime": "2026-12-26T08:10:12.024000+00:00"
}
```

> 이미지 소유자 확인 (CloudShell 의 출력 가리기 필터가 12자리 숫자를 모두 계정 ID 로 가려 버려서, 소유자만 가리지 않고 다시 조회한 원문):

```text
$ aws ec2 describe-images --image-ids ami-02b1f54355f068a87 --query 'Images[0].{ImageId:ImageId,Owner:OwnerId,OwnerAlias:ImageOwnerAlias,Name:Name}'
{
    "ImageId": "ami-02b1f54355f068a87",
    "Owner": "099720109477",
    "OwnerAlias": "amazon",
    "Name": "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-20261218"
}
```

- `CpuCredits = standard` → t3 의 **무제한(unlimited) 모드가 아니라서** CPU 를 많이 써도 추가 요금이 붙지 않는다.
- 22번은 내 IP `/32` 하나만, 80번 등 다른 포트는 열지 않았다.

## 5. SSH 접속 → 인스턴스 안인지 확인 (내 PC → 인스턴스)

처음에는 접속이 2분 동안 계속 **시간 초과**였다 (`troubleshooting.md` 2번). 원인을 찾고 규칙을 보정한 뒤의 결과:

```text
$ ssh -i ~/.ssh/codyssey-practice-key ubuntu@54.117.157.131 'bash -s' < scripts/whoami_check.sh
$ hostname
ip-172-31-39-21
$ whoami
ubuntu
$ uname -r
7.0.0-1021-aws
$ grep PRETTY_NAME /etc/os-release
PRETTY_NAME="Ubuntu 24.04.5 LTS"
$ python3 --version
Python 3.12.3
$ curl http://169.254.169.254/latest/meta-data/instance-id   # 인스턴스 메타데이터 (IMDSv2)
i-08dddf289b7d8b2a3
$ curl .../meta-data/instance-type ; .../placement/region ; .../local-ipv4
t3.micro
ap-northeast-2
172.31.39.21
```

`hostname` 이 `ip-172-31-39-21`, 메타데이터의 instance-id 가 CloudShell 에서 만든 `i-08dddf289b7d8b2a3` 와 같다 → 내 PC 가 아니라 **인스턴스 안**이다.

이 SSH 접속이 실제로 어느 공인 IP 에서 왔는지 (통신사 공유 IP 확인용):

```text
$ ssh ubuntu@54.117.157.131 'echo $SSH_CLIENT'   # 이 SSH 접속이 어느 공인 IP 에서 왔는지 (통신사 공유 IP 확인용)
211.234.x.x 60949 22
```

## 6. 웹 서버 (인스턴스 안)

```text
$ ssh ubuntu@54.117.157.131 'bash -s' < scripts/web_setup.sh
$ sudo apt-get update -qq && sudo apt-get install -y -qq nginx
(설치 완료: nginx version: nginx/1.24.0 (Ubuntu))

$ systemctl is-active nginx && systemctl is-enabled nginx
active
enabled

$ echo '<h1>Codyssey 3-1 ...</h1>' | sudo tee /var/www/html/index.html
<!doctype html>
<html lang="ko"><meta charset="utf-8"><title>codyssey 3-1</title>
<h1>Codyssey 3-1: 클라우드 작업 공간</h1>
<p>host=ip-172-31-39-21, written at 2026-12-26T08:24:55Z</p>
</html>

$ curl -I http://localhost
HTTP/1.1 200 OK
Server: nginx/1.24.0 (Ubuntu)
Date: Sat, 26 Dec 2026 08:24:55 GMT
Content-Type: text/html
Content-Length: 201
Last-Modified: Sat, 26 Dec 2026 08:24:55 GMT
Connection: keep-alive
ETag: "6b2f79d7-c9"
Accept-Ranges: bytes

$ curl -s http://localhost
<!doctype html>
<html lang="ko"><meta charset="utf-8"><title>codyssey 3-1</title>
<h1>Codyssey 3-1: 클라우드 작업 공간</h1>
<p>host=ip-172-31-39-21, written at 2026-12-26T08:24:55Z</p>
</html>
```

**설치와 응답을 한 블록으로 압축** (위 원문에서 줄만 골라낸 것):

```text
$ sudo apt-get update -qq && sudo apt-get install -y -qq nginx
(설치 완료: nginx version: nginx/1.24.0 (Ubuntu))
$ systemctl is-active nginx && systemctl is-enabled nginx
active
enabled
$ curl -I http://localhost
HTTP/1.1 200 OK
Server: nginx/1.24.0 (Ubuntu)
```

위 원문 블록이 **설치 → 실행 상태 → 페이지 작성 → 응답 확인** 순서 그대로다: `apt-get install nginx` (nginx/1.24.0) → `systemctl is-active/is-enabled` = `active`/`enabled` → `index.html` 작성 → **`curl -I http://localhost` → `HTTP/1.1 200 OK`** → `curl -s` 로 방금 쓴 본문이 그대로 나옴.

| 이 200 으로 확인되는 것 | 이 200 으로는 확인되지 않는 것 |
| --- | --- |
| Nginx 가 설치·실행 중이고 80번에서 요청을 받는다 | **바깥(인터넷)에서도 열린다** — 아니다. 보안 그룹에 80번이 없어 내 PC 에서는 시간 초과 (아래 관찰) |
| 기본 사이트 설정이 `/var/www/html/index.html` 을 정상 응답한다 (본문 일치) | 재부팅 뒤에도 뜬다 — `enabled` 로 예상했고, 9장 재시작 후 200 으로 따로 확인 |
| | HTTPS, 다른 경로, 부하에서의 동작 |

### 관찰·재현 (내 PC)

```text
[실험] 같은 키를 복사해 Users 그룹에도 읽기를 허용한 뒤 접속
$ icacls ~/.ssh/codyssey-practice-key-loose-test
C:\Users\CEO\.ssh\codyssey-practice-key-loose-test BUILTIN\Users:(R)
                                                   NT AUTHORITY\SYSTEM:(I)(F)
                                                   BUILTIN\Administrators:(I)(F)
                                                   DESKTOP-0CC0OQH\CEO:(I)(F)

1 파일을 처리했으며 0 파일은 처리하지 못했습니다.
$ ssh -i ~/.ssh/codyssey-practice-key-loose-test ubuntu@54.117.157.131 hostname
Bad permissions. Try removing permissions for user: BUILTIN\\Users (S-1-5-32-545) on file C:/Users/CEO/.ssh/codyssey-practice-key-loose-test.
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
@         WARNING: UNPROTECTED PRIVATE KEY FILE!          @
@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@@
Permissions for 'C:\\Users\\CEO\\.ssh\\codyssey-practice-key-loose-test' are too open.
It is required that your private key files are NOT accessible by others.
This private key will be ignored.
Load key "C:\\Users\\CEO\\.ssh\\codyssey-practice-key-loose-test": bad permissions
ubuntu@54.117.157.131: Permission denied (publickey).
(exit 255)
(실험용 복사본은 바로 삭제함)

$ curl -sS -m 8 -o /dev/null -w '%{http_code}' http://54.117.157.131   # 내 PC 에서
curl: (28) Connection timed out after 8005 milliseconds
000
(exit 28)
```

- 키 파일에 다른 사용자(Users 그룹) 읽기 권한이 있으면 OpenSSH 가 **키를 무시**하고 `Permission denied (publickey)` 로 끝난다 → 2장의 권한 제한이 필요한 이유.
- 내 PC 에서 `http://<공인 IP>` 는 **시간 초과**: 보안 그룹에서 80번을 열지 않았기 때문 (3-1 범위는 인스턴스 안 `localhost` 확인까지). 실험용 키 복사본은 바로 삭제했다.

## 7. 인스턴스 안에서 AI API 호출

- 키는 내 PC 의 Windows 사용자 환경변수에만 있고, `printf '%s\n' "$AI_API_KEY" | ssh ... 'read -rs AI_API_KEY; export AI_API_KEY; python3 call_once.py; unset AI_API_KEY'` 로 **표준입력**을 통해 넘겼다. 키가 SSH 명령줄·인스턴스 디스크·셸 기록에 남지 않는다.
- 모델: `gemini-3.5-flash-lite` (같은 날 `gemini-2.5-flash` 는 신규 사용자에게 404 → `troubleshooting.md` 5번)

```text
$ /c/Windows/System32/OpenSSH/scp.exe -i C:\Users\CEO\.ssh\codyssey-practice-key -o UserKnownHostsFile=C:\Users\CEO\Documents\aws31-kit\logs\known_hosts C:\Users\CEO\Documents\codyssey-cloud-ai-workspace\scripts\call_once.py ubuntu@54.117.157.131:call_once.py
(exit 0)

$ curl -sS -o /dev/null -w '%{http_code}' https://generativelanguage.googleapis.com/   # 인스턴스 안
404

$ ssh ubuntu@54.117.157.131 '<표준입력으로 키를 읽어 export → python3 call_once.py → unset>'   # 키는 printf | ssh 로 전달
[확인] AI_API_KEY 길이=53자, 앞 4글자=AQ.A****
[요청] POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent
[요청 본문] {"contents": [{"role": "user", "parts": [{"text": "클라우드 서버(EC2) 안에서 AI API 를 호출하는 중입니다. 한국어 한 문장으로 인사해 주세요."}]}], "generationConfig": {"temperature": 0.7, "maxOutputTokens": 256, "thinkingConfig": {"thinkingLevel": "minimal"}}}
[응답 상태 코드] 200
[응답 본문 원문]
{
  "candidates": [
    {
      "content": {
        "parts": [
          {
            "text": "클라우드 서버에서 AI API를 호출하며 개발하시느라 수고가 많으십니다! 오늘 하루도 원하시는 결과를 멋지게 얻으시길 응원합니다.",
            "thoughtSignature": "EqMBCqABAVjVB3vqqiIJNZ1ft1NW6oUEMTbZs/sF7rn57SMLJsZJHeJutvPYvu5wD7OVNZc4XWkj+GJ6o+lUkDaBHUIx5fjELNeJtH574gPyqxwghqChVXz/ZnNQ0ubKpEVnhUZPw9/4f74dIli5OqC49unUxGnUWJcvG7egkPiceMlF4t4m53IeXTAii/w1xRboW6/u+HXuj0FT2RlZOt5ZbhaYgA=="
          }
        ],
        "role": "model"
      },
      "finishReason": "STOP",
      "index": 0
    }
  ],
  "usageMetadata": {
    "promptTokenCount": 29,
    "candidatesTokenCount": 39,
    "totalTokenCount": 68,
    "promptTokensDetails": [
      {
        "modality": "TEXT",
        "tokenCount": 29
      }
    ],
    "serviceTier": "standard"
  },
  "modelVersion": "gemini-3.5-flash-lite",
  "responseId": "AHova6ykL7mWosUPr82mqAw"
}
[응답 글] 클라우드 서버에서 AI API를 호출하며 개발하시느라 수고가 많으십니다! 오늘 하루도 원하시는 결과를 멋지게 얻으시길 응원합니다.
[모델] gemini-3.5-flash-lite / [사용량] 입력 29 · 출력 39 · 합계 68 토큰
(exit 0)
```

### 잘못된 키로 호출하면 (재현)

```text
$ (잘못된 키 'invalid-key-for-test' 로 같은 호출)
[확인] AI_API_KEY 길이=20자, 앞 4글자=inva****
[요청] POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent
[요청 본문] {"contents": [{"role": "user", "parts": [{"text": "클라우드 서버(EC2) 안에서 AI API 를 호출하는 중입니다. 한국어 한 문장으로 인사해 주세요."}]}], "generationConfig": {"temperature": 0.7, "maxOutputTokens": 256, "thinkingConfig": {"thinkingLevel": "minimal"}}}
[응답 상태 코드] 400
[응답 본문 원문]
{
  "error": {
    "code": 400,
    "message": "API key not valid. Please pass a valid API key.",
    "status": "INVALID_ARGUMENT",
    "details": [
      {
        "@type": "type.googleapis.com/google.rpc.ErrorInfo",
        "reason": "API_KEY_INVALID",
        "domain": "googleapis.com",
        "metadata": {
          "service": "generativelanguage.googleapis.com"
        }
      },
      {
        "@type": "type.googleapis.com/google.rpc.LocalizedMessage",
        "locale": "en-US",
        "message": "API key not valid. Please pass a valid API key."
      }
    ]
  }
}
(exit 1)
```

### 7-0. 요청 · 응답 · 마스킹을 한 표로

| 구분 | 값 (위 원문에서) |
| --- | --- |
| 키 전달 | 내 PC 환경변수 → `printf \| ssh` 표준입력 → 인스턴스 `read -rs` → 환경변수 `AI_API_KEY` (파일·명령줄에 없음) |
| 화면 표시(마스킹) | `[확인] AI_API_KEY 길이=53자, 앞 4글자=AQ.A****` |
| 요청 | `POST https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent` · 헤더 `x-goog-api-key` (URL 에 키 없음) · 본문 `{"contents":[{"role":"user","parts":[{"text":"클라우드 서버(EC2) 안에서 AI API 를 호출하는 중입니다. …"}]}], "generationConfig":{"temperature":0.7,"maxOutputTokens":256,"thinkingConfig":{"thinkingLevel":"minimal"}}}` |
| 응답 상태 코드 | **200** |
| 응답 본문 핵심 | `text`: "클라우드 서버에서 AI API를 호출하며 개발하시느라 수고가 많으십니다! …" · `finishReason: STOP` · `modelVersion: gemini-3.5-flash-lite` · 토큰 29/39/68 |
| 호출 후 | `unset AI_API_KEY`, 새 접속 `printenv \| grep -c AI_API_KEY` = 0 (8장) |

### 7-1. 정상 응답과 오류 응답 나란히 보기

| 항목 | 정상 (실제 키) | 오류 (일부러 틀린 키) |
| --- | --- | --- |
| 키 확인 | 길이 53자, 앞 4글자만 표시 `AQ.A****` | 길이 20자 `inva****` |
| 요청 | 같은 URL·같은 본문 (`gemini-3.5-flash-lite:generateContent`) | 같음 |
| 상태 코드 | **200** | **400** |
| 본문 핵심 | `candidates[0].content.parts[0].text` = 생성된 한국어 문장, `finishReason: STOP` | `error.status: INVALID_ARGUMENT`, `reason: API_KEY_INVALID` |
| 사용량 | 입력 29 · 출력 39 · 합계 68 토큰, `modelVersion: gemini-3.5-flash-lite` | 없음 (과금 대상 아님) |
| 스크립트 종료 코드 | 0 | 1 |

키가 틀려도 **401 이 아니라 400** 이 오므로, 상태 코드만 보지 말고 본문의 `reason` 으로 원인을 구분해야 한다.

### 7-2. 이 "200" 으로 확인되는 것과 확인되지 않는 것

**짧은 요약**

| ✅ 확인됨 | ❌ 확인 안 됨 |
| --- | --- |
| 인스턴스 → 인터넷(HTTPS) 연결 | 답의 정확성 |
| 키 유효 + 모델 호출 권한 | 사용 한도·요금 |
| 요청 형식이 맞음 | 키가 어딘가 남았는지 (→ 8장에서 따로 검사) |
| 답 생성 완료 (`STOP`, 본문 있음) | 매번 성공·지연 안정성 |
| 실제 모델·토큰 수 | 모델이 계속 제공되는지 |

**자세히**

| 200 + 본문으로 **확인된 것** | 200 만으로는 **확인되지 않는 것** (따로 확인하거나 한계로 남김) |
| --- | --- |
| 인스턴스에서 바깥으로 나가는 길(기본 VPC → 인터넷 게이트웨이), DNS, HTTPS(TLS) 연결이 된다 | **답의 품질·사실 여부** — 200 은 "생성에 성공"일 뿐 내용이 맞다는 뜻이 아니다 |
| 키가 유효하고, 이 모델을 부를 권한이 있다 (틀린 키는 400 으로 대조) | **한도·요금** — 무료 한도가 얼마 남았는지, 많이 호출하면 429(한도 초과)가 나는지는 1회 호출로 알 수 없다 |
| 요청 형식(JSON 본문, `x-goog-api-key` 헤더, `thinkingLevel`)을 서버가 받아들였다 | **키 노출 여부** — 응답이 성공해도 키가 어딘가에 남았을 수 있다. 그래서 8장에서 별도로 검사했다 (그리고 실제로 문제를 찾았다) |
| 모델이 답을 끝까지 만들었다 (`finishReason: STOP`, 본문 `text` 존재 — 빈 응답이 아님) | **안정성·지연** — 1회 성공이 매번 성공·빠른 응답을 보장하지 않는다 (재시도·타임아웃 30초는 스크립트에만 반영) |
| 실제로 응답한 모델과 사용량 (`modelVersion`, 토큰 수) | **모델이 계속 제공된다** — 같은 날 `gemini-2.5-flash` 는 404 로 막혔다 (troubleshooting 5). 모델 이름은 바뀔 수 있다 |
| | **다른 곳에서도 된다** — 이 인스턴스(이 IP)에서 1회 성공을 확인한 것이고, 키의 사용 제한(IP·앱 제한) 설정은 따로 확인하지 않았다 |

정리하면, 이 200 은 "**인스턴스 안에서 환경변수 키로 AI API 에 실제로 연결해 응답을 받을 수 있다**"까지를 증명한다. 결과 내용의 정확성, 비용·한도, 보안은 각각 다른 확인이 필요하다.

## 8. 키가 인스턴스에 남지 않았는지 확인 → 문제 발견 → 정리

### 8-1. 첫 검사 (문제 있는 방식)

```text
$ printenv | grep -c AI_API_KEY      # 새 접속의 환경변수
0
$ ls -la ~ ; wc -l ~/.bash_history 2>/dev/null
total 32
drwxr-x--- 4 ubuntu ubuntu 4096 Dec 26 08:25 .
drwxr-xr-x 3 root   root   4096 Dec 26 08:12 ..
-rw-r--r-- 1 ubuntu ubuntu  220 Mar 31  2024 .bash_logout
-rw-r--r-- 1 ubuntu ubuntu 3771 Mar 31  2024 .bashrc
drwx------ 2 ubuntu ubuntu 4096 Dec 26 08:24 .cache
-rw-r--r-- 1 ubuntu ubuntu  807 Mar 31  2024 .profile
drwx------ 2 ubuntu ubuntu 4096 Dec 26 08:12 .ssh
-rw-r--r-- 1 ubuntu ubuntu    0 Dec 26 08:24 .sudo_as_admin_successful
-rw-rw-r-- 1 ubuntu ubuntu 3071 Dec 26 08:25 call_once.py
(~/.bash_history 없음: 대화형 셸을 쓰지 않아 기록 파일 자체가 없음)
$ grep -c AI_API_KEY ~/.bash_history ~/.bashrc ~/.profile 2>/dev/null
/home/ubuntu/.bashrc:0
/home/ubuntu/.profile:0
$ grep -rlF -- "<키 값>" ~ /tmp /etc 2>/dev/null | wc -l   # 키 값 자체로 파일 전체 검색
2
$ sudo journalctl --since -1h | grep -cF -- "<키 값>"   # 시스템 로그
1
```

`~/.bash_history` 는 없고 새 접속 환경변수에도 키가 없지만, **파일 2개·저널 1건에서 키가 발견**됐다. 원인은 검사 명령 자체였다: `sudo grep -rlF -- "<키>"` 처럼 키를 sudo 명령줄에 넣었고, sudo 는 실행한 명령줄을 `/var/log/auth.log` 와 저널에 남긴다 (`troubleshooting.md` 4번).

### 8-2. 정리 + 안전한 방식으로 재검사

```text
[원인] 앞 단계 검사에서 sudo grep 명령줄에 키를 그대로 넣어, sudo 가 그 명령줄을 로그에 남김
$ sudo grep -rlF -f <메모리의 키 파일> /home /root /tmp /etc /var/log   # 키가 들어 있는 파일 목록
/var/log/auth.log
/var/log/journal/ec2e73eaba50aec7f1d3225da6715b83/user-1000.journal
$ sudo grep -F -f <키 파일> /var/log/auth.log | sed 키→[KEY]   # 어떤 줄인지 (키는 가림)
2026-12-26T08:25:40.265134+00:00 ip-172-31-39-21 sudo:   ubuntu : PWD=/home/ubuntu ; USER=root ; COMMAND=/usr/bin/grep -rlF -- [KEY] /home /root /tmp /etc /var/log
$ (텍스트 로그) 키 문자열을 [REDACTED] 로 바꾸기
  정리: /var/log/auth.log
$ sudo journalctl --rotate && sudo journalctl --vacuum-time=1s   # 이진 저널은 회전 후 지난 기록 삭제
Vacuuming done, freed 0B of archived journals from /run/log/journal.

===== 다시 확인 (명령줄에 키 없음) =====
$ sudo grep -rlF -f <키 파일> /home /root /tmp /etc /var/log | wc -l
0
$ sudo journalctl | grep -cF -f <키 파일>
0
$ sudo grep -c "grep -rlF --" /var/log/auth.log   # 예전 검사 명령 흔적(키는 가려짐)
2
$ ls /dev/shm/.k.* 2>/dev/null | wc -l
0
```

**비밀 값 이동 경로와 차단 지점 (한 그림)**

```text
 [내 PC]                                   [인스턴스]
 Windows 사용자 환경변수 AI_API_KEY
        │  (화면엔 *, Read-Host -AsSecureString)
        ▼
 printf '%s\n' "$AI_API_KEY"  ──stdin──▶ read -rs AI_API_KEY ──▶ export (이 세션만) ──▶ call_once.py
        │                                     │                                           │ 헤더 x-goog-api-key
        │                                     │                                           ▼
        │                                     │                                Gemini API (HTTPS)
        │                                     └──▶ unset AI_API_KEY (끝나면 지움)
  ✗ 차단: SSH 명령줄에 키 없음 (sshd·ps 에 안 보임)
  ✗ 차단: 인스턴스 디스크에 파일로 쓰지 않음 (.bashrc·.env 없음)
  ✗ 차단: 대화형 셸을 안 써서 ~/.bash_history 자체가 없음
  ✗ 차단: URL 쿼리(?key=)가 아니라 헤더로 보냄 → 웹 로그·프록시에 안 남음
  ✗ 차단: 로그·문서에는 길이와 앞 4글자만, 저장 전 grep 으로 키 포함 여부 자동 검사
  ⚠ 뚫린 곳(발견·수정): 검사용 `sudo grep "<키>"` 명령줄 → sudo 로그 → 8-2 에서 지우고 `grep -f <RAM 파일>` 로 바꿈
```

**비밀 값 취급 원칙 (이번에 정한 것)**

1. 키는 **명령줄 인자로 넘기지 않는다** — 명령줄은 `ps`, sudo 로그(`auth.log`, 저널), 셸 기록에 남는다.
2. 넘길 때는 **표준입력**(`printf '%s\n' "$KEY" | ssh ... 'read -rs KEY'`)이나 **권한 600 의 임시 파일**을 쓴다.
3. 임시 파일은 디스크가 아닌 **RAM(`/dev/shm`)** 에 만들고, 끝나면 `shred -u` 로 지운다.
4. 화면·로그에는 길이와 앞 4글자만 (`AQ.A****`), 기록 파일은 저장 전에 키 문자열이 들어갔는지 자동 검사한다 (스크립트의 `grep -qF` 검사).
5. 키는 저장소에 두지 않는다 — 내 PC 는 Windows 사용자 환경변수, 인스턴스는 그 세션의 환경변수에만.

키는 RAM 위 임시 파일(`/dev/shm`, 권한 600)로만 넘기고 `grep -f <파일>` 로 찾아서 **명령줄에 키가 나타나지 않게** 했다. 정리 후 파일 0개, 저널 0건, 임시 파일도 삭제(`shred -u`). `auth.log` 에 남은 예전 검사 명령 2줄은 키 자리가 `[REDACTED]` 로 바뀐 상태다.

## 9. (보너스) 중지 → 시작 비교

### 9-1. 끄기 전 (인스턴스 안)

```text
$ echo saved-in-home > ~/marker_home.txt; echo saved-in-tmp > /tmp/marker_tmp.txt; nohup sleep 99999 &
ok
$ ssh ubuntu@54.117.157.131 'bash -s' < scripts/stop_start_probe.sh
instance-id   : i-08dddf289b7d8b2a3
public-ipv4   : 54.117.157.131
local-ipv4    : 172.31.39.21
boot time     : 2026-12-26 08:12:04  (uptime up 16 minutes)
home marker   : saved-in-home 08:28:22
/tmp marker   : saved-in-tmp 08:28:22
nginx         : active=active enabled=enabled
index.html    : <!doctype html><html lang="ko"><meta charset="utf-8"><title
curl -I       : HTTP/1.1 200 OK
bg process    : 실행 중
AI_API_KEY env: 0
root volume   :    8G vol00bc8d0c5ce98c3b3
```

### 9-2. 중지·시작 (CloudShell)

```text
[끄기 전]
{
    "State": "running",
    "PublicIp": "54.117.157.131",
    "PrivateIp": "172.31.39.21",
    "Volume": "vol-00bc8d0c5ce98c3b3"
}
$ aws ec2 stop-instances --instance-ids i-08dddf289b7d8b2a3
stopping
[꺼진 상태]
{
    "State": "stopped",
    "PublicIp": null,
    "PrivateIp": "172.31.39.21",
    "Volume": "vol-00bc8d0c5ce98c3b3"
}
$ aws ec2 start-instances --instance-ids i-08dddf289b7d8b2a3
pending
[다시 켠 뒤]
{
    "State": "running",
    "PublicIp": "52.78.158.99",
    "PrivateIp": "172.31.39.21",
    "Volume": "vol-00bc8d0c5ce98c3b3"
}
```

### 9-3. 다시 켠 뒤 (인스턴스 안)

```text
$ ssh ubuntu@52.78.158.99 'bash -s' < scripts/stop_start_probe.sh
instance-id   : i-08dddf289b7d8b2a3
public-ipv4   : 52.78.158.99
local-ipv4    : 172.31.39.21
boot time     : 2026-12-26 08:29:08  (uptime up 1 minute)
home marker   : saved-in-home 08:28:22
/tmp marker   : (없음)
nginx         : active=active enabled=enabled
index.html    : <!doctype html><html lang="ko"><meta charset="utf-8"><title
curl -I       : HTTP/1.1 200 OK
bg process    : 없음
AI_API_KEY env: 0
root volume   :    8G vol00bc8d0c5ce98c3b3
```

| 항목 | 중지 전 | 다시 시작 후 | 이유 |
| --- | --- | --- | --- |
| 인스턴스 ID | i-08dddf289b7d8b2a3 | i-08dddf289b7d8b2a3 (같음) | 같은 인스턴스를 껐다 켬 |
| **공인 IPv4** | 54.117.157.131 | **52.78.158.99 (바뀜)** | 자동 할당 공인 IP 는 중지 때 반납, 시작 때 새로 받음 (중지 중에는 `null`) |
| 사설 IPv4 | 172.31.39.21 | 172.31.39.21 (같음) | 네트워크 인터페이스가 그대로 붙어 있음 |
| 루트 볼륨 | vol-00bc8d0c5ce98c3b3 | 같음 | EBS 는 중지해도 남음 (보관 요금은 계속) |
| `~/marker_home.txt` | 있음 | **있음** | EBS 에 저장된 파일 |
| `/tmp/marker_tmp.txt` | 있음 | **없음** | Ubuntu 는 부팅 때 `/tmp` 를 비움 |
| 백그라운드 프로세스 | 실행 중 | **없음** | 메모리 상태는 재부팅으로 사라짐 |
| Nginx | active/enabled | active/enabled | `enabled` 라서 부팅 때 자동 시작 |
| `curl -I localhost` | 200 OK | 200 OK | |
| 부팅 시각 | 08:12:04 | 08:29:08 | 새로 부팅됨 |

→ 고정 주소가 필요하면 Elastic IP 를 붙여야 한다 (대신 붙어 있지 않으면 요금). SSH 접속 주소도 새 IP(52.78.158.99)로 바꿔서 접속했다.

## 10. 정리와 확인 (CloudShell)

```text
$ aws ec2 terminate-instances --instance-ids i-08dddf289b7d8b2a3
-----------------------------------------------------
|                TerminateInstances                 |
+---------+-----------------------+-----------------+
|  From   |          Id           |       To        |
+---------+-----------------------+-----------------+
|  running|  i-08dddf289b7d8b2a3  |  shutting-down  |
+---------+-----------------------+-----------------+
$ aws ec2 wait instance-terminated --instance-ids i-08dddf289b7d8b2a3
(terminated)
$ aws ec2 delete-key-pair --key-name codyssey-practice-key
{
    "Return": true,
    "KeyPairId": "key-0b9016b1d6c72e0e7"
}
$ aws ec2 delete-security-group --group-id sg-0b6ef5b60f7b00ce6
{
    "Return": true,
    "GroupId": "sg-0b6ef5b60f7b00ce6"
}

===== 정리 후 다시 조회 =====
$ aws ec2 describe-instances --instance-ids i-08dddf289b7d8b2a3
---------------------------------------------------
|                DescribeInstances                |
+----------------------+-----------+--------------+
|      InstanceId      | PublicIp  |    State     |
+----------------------+-----------+--------------+
|  i-08dddf289b7d8b2a3 |  None     |  terminated  |
+----------------------+-----------+--------------+
$ aws ec2 describe-volumes --volume-ids vol-00bc8d0c5ce98c3b3

aws: [ERROR]: An error occurred (InvalidVolume.NotFound) when calling the DescribeVolumes operation: The volume 'vol-00bc8d0c5ce98c3b3' does not exist.
$ aws ec2 describe-volumes --query 'length(Volumes)'
0
$ aws ec2 describe-key-pairs --query 'length(KeyPairs)'
0
$ aws ec2 describe-security-groups --query 'SecurityGroups[].GroupName'
default
$ aws ec2 describe-addresses --query 'length(Addresses)'   # Elastic IP
0
```

남은 자원: 인스턴스 `terminated`, 볼륨 0, 키 페어 0, Elastic IP 0, 보안 그룹은 기본(`default`)만. 자원별 표는 `cleanup-checklist.md`.

## 11. CloudTrail: 생성과 종료 기록 (CloudShell)

```text
$ aws cloudtrail lookup-events --lookup-attributes AttributeKey=ResourceName,AttributeValue=i-08dddf289b7d8b2a3
---------------------------------------------------------------------------------------------
|                                       LookupEvents                                        |
+--------------------+-----------------------+-----------------------------+----------------+
|        Event       |       Resource        |            Time             |     User       |
+--------------------+-----------------------+-----------------------------+----------------+
|  TerminateInstances|  i-08dddf289b7d8b2a3  |  2026-12-26T08:31:28+00:00  |  practice-user |
|  StartInstances    |  i-08dddf289b7d8b2a3  |  2026-12-26T08:29:03+00:00  |  practice-user |
|  StopInstances     |  i-08dddf289b7d8b2a3  |  2026-12-26T08:28:45+00:00  |  practice-user |
|  RunInstances      |  i-08dddf289b7d8b2a3  |  2026-12-26T08:11:59+00:00  |  practice-user |
+--------------------+-----------------------+-----------------------------+----------------+
```

`RunInstances`(08:11:59) 와 `TerminateInstances`(08:31:28) 가 모두 `practice-user` 로 기록됐다. 4장의 LaunchTime, 10장의 종료 시점과 같다.
