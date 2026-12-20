# 로컬 LLM 노드(SKY-AI01) 구축 가이드 — FA401UU-RG032

> **담당:** R-AI · **코드:** `skylogis-ai-legacy` 레포 `ai/`(노트북 노드 배포 스크립트, 장비 작업 폴더 `~/skylogis-ai/`) · **근거:** [`ai-anomaly-timeline-module.md`](ai-anomaly-timeline-module.md) · **상태:** 이전 구조(노트북 C `SKY-AI01`, Ollama) 구축 기록. 원본 "06 로컬 LLM 환경 구축 가이드라인 V1.0"에 실측 보정을 반영한 실행 문서이며 본문은 2026-12-07 기준 그대로다. 2026-12-09 재설계 뒤 분석은 새 AI 서버(로컬 `oMLX`)로 옮겨져 **현행 분석 경로가 아니다**(현행은 [`ai-server-live-analysis.md`](ai-server-live-analysis.md)). 노트북 C는 AI 노드에서 제외되었다(D-57, 사용자 확정 2026-12-17)
>
> **이 문서를 읽는 법:** STEP 1~3(OS·BIOS·드라이버·디스크)과 STEP 6(관제망 전환)은 노트북 노드 재구축 때만 쓴다. STEP 4~5의 Ollama 모델·DuckDB·Streamlit 구성과 아래 실측 보정 5번의 입력 설명(`alerts.json`·`archives.json`)은 이전 구조(D-53) 기준이라 현행 구조에 적용되지 않는다.
>
> **실측 보정 요약** — [`local-llm-build-log.md`](local-llm-build-log.md)에서 확인된 차이를 아래 본문에 `(실측 보정)`으로 표시했다.
> 1. BIOS UMA 선택지가 1·2·3·4GB뿐이면 최솟값 `1G`를 고른다.
> 2. `powerprofilesctl set performance`는 `sudo`가 필요하다(없으면 권한 거부가 `|| true`에 가려져 미적용).
> 3. Foundation-Sec는 가이드의 저장소가 없어 `Foundation-Sec-1.1-8B-Instruct-Q4_K_M-GGUF`를 받고, 채팅 템플릿을 넣은 Modelfile이 필요하다.
> 4. Modelfile에 `PARAMETER num_gpu 99`가 없으면 `100% GPU` 상주가 안 된다(32/37층만 GPU).
> 5. AI 입력은 Wazuh(`alerts.json`·`archives.json`, D-53)뿐이므로 `data/s3_logs/`는 쓰지 않는다.
> 6. 다른 PC에서 SSH로 접속하려면 `openssh-server`가 필요하다(관제망 격리 모드에서는 수신 차단).
> 7. 구축·개발 중에는 전환 스크립트 대신 USB 유선랜 무-게이트웨이(`10.20.40.20/24`) + Wi-Fi 동시 연결과 상시 UFW를 쓰고, 분석·시연 시 Wi-Fi OFF로 격리한다(D-46).

- **기준 설계서:** [`ai-anomaly-timeline-module.md`](ai-anomaly-timeline-module.md) (원본 05 세부계획서 V1.2)
- **대상 하드웨어:** **ASUS TUF Gaming A14 (`FA401UU-RG032`)** — AI 전용 별도 노트북
  - CPU: AMD Ryzen 7 8845HS (8C/16T) + 내장 Radeon 780M
  - GPU: NVIDIA GeForce RTX 4050 Laptop (6GB GDDR6, 최대 100W)
  - RAM / SSD: 16GB LPDDR5X-7500 온보드 / 512GB NVMe SSD (Windows 11 Home, **`142GB` 미할당 공간 확보 완료**)
- **목표 구성:** 확보된 **`142GB`** 단일 `ext4` 파티션에 Ubuntu `24.04 LTS` 멀티부팅 구축 + `RTX 4050` 가용 VRAM 최대 확보(`~5.85 GiB`) + `Ollama` 로컬 LLM & `DuckDB`/`Streamlit` 분석 대시보드 세팅 + 관제망(`10.20.40.20/24`) 유선 직결 전환 구성

---

## STEP 0. 사전 준비물 체크

1. **8GB 이상 빈 USB 메모리 1개** (부팅 디스크 제작용 — 내부 데이터 초기화됨)
2. **200W 정품 전원 어댑터 연결 필수** *(USB-PD 충전기 사용 시 GPU 전력이 절반으로 제한되므로 구축 및 추론 시 항상 정품 어댑터 연결)*
3. **USB 유선랜 어댑터** (보유 중인 어댑터 — 초기 패키지·모델 다운로드 후 STEP 6 관제망 스위치 직결 시 사용)
4. *(만약을 위한 비상용)* 스마트폰 USB 충전/데이터 케이블 1개 *(초기 우분투 설치 직후 커널 업데이트 전 Wi-Fi가 안 잡힐 경우 스마트폰 USB 테더링으로 즉시 인터넷 연결 가능)*

---

## STEP 1. Windows 11 Home 사전 작업 및 `142GB` 미할당 공간 확인

기존 Windows 11 Home에서 부팅 충돌과 시간 오차를 막고, 확보된 **`142GB` 미할당 공간**을 점검합니다.

### 1-1. 장치 암호화 OFF 확인 (Windows Home 주의점 1초 점검)
Windows 11 Home은 정식 BitLocker 메뉴가 막혀 있지만, 간혹 MS 계정 로그인 시 간소화된 **'장치 암호화'** 토글만 자동 켜져 있는 경우가 있습니다.
- Windows `설정(Win + I)` → `개인 정보 및 보안` → **`장치 암호화`** 메뉴가 보인다면 **`끔(Off)`** 상태인지 확인합니다(켜져 있다면 끄고 해독 완료 후 진행, 메뉴 자체가 없다면 이미 암호화 미적용 상태이므로 바로 다음 단계로 진행).

### 1-2. 빠른 시작 해제 및 시계 UTC 통일 (관리자 PowerShell)
Windows `빠른 시작`이 켜져 있으면 재부팅 시 Wi-Fi 칩셋(`MT7922`)이 잠겨 우분투에서 무선랜이 안 잡힐 수 있으므로 반드시 끕니다. 또한 멀티부팅 시 시간이 9시간 틀어지지 않도록 메인보드 시계를 프로젝트 표준인 **UTC**로 맞춥니다.

Windows 시작 버튼 우클릭 → **`터미널(관리자)` 또는 `PowerShell(관리자)`** 실행 후 아래 두 줄을 붙여넣어 실행합니다.

```powershell
# 1. Windows 빠른 시작(Hiberboot) 비활성화 (Wi-Fi/블루투스 먹통 방지)
powercfg /h off
Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" -Name "HiberbootEnabled" -Value 0 -Type DWord

# 2. 메인보드 하드웨어 시계(RTC)를 UTC로 고정 (전 구간 UTC 원칙 — hosts-and-network.md §7)
Set-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation" -Name "RealTimeIsUniversal" -Value 1 -Type DWord
```
*(참고: `powercfg /h off`를 실행하면 숨겨진 최대절전 파일 수 GB가 지워지면서 디스크 축소 가능 용량도 깔끔하게 확보됩니다.)*

### 1-3. Ubuntu `24.04 LTS` 부팅 USB 제작
1. **Ubuntu 공식 최신 포인트 릴리스 ISO 다운로드:** **Ubuntu Desktop `24.04.2 LTS` (또는 최신 `24.04.x` 64-bit ISO)** 파일을 내려받습니다 *(커널 6.11 이상이 기본 포함되어 Ryzen 8845HS 호환성이 높음)*.
2. **Rufus 실행** ([rufus.ie](https://rufus.ie) 포터블 버전 권장):
   - `장치`: 준비한 USB 선택
   - `부트 선택`: 다운로드한 Ubuntu `24.04.x` ISO 선택
   - `파티션 구성`: **`GPT`** / `대상 시스템`: **`UEFI (비 CSM)`**
   - `시작` 클릭 → 메시지 창이 뜨면 **`ISO 이미지 모드(권장)`** 선택 후 완료될 때까지 대기합니다.

### 1-4. Windows 디스크 관리 `142GB` 미할당 공간 확인 (완료)
1. `Win + X` → **`디스크 관리(Disk Management)`** 에서 검은색 띠로 표시된 **`약 142 GB 할당되지 않음(Unallocated)`** 공간을 확인합니다.
   - *(참고: Windows NTFS의 이동 불가 시스템 파일 위치 때문에 `220GB` 중 `142GB`까지만 축소된 것은 정상이며, 로컬 LLM 모델 3종과 패키지 2·3 전체 실사용량인 `~68~78GB` 대비 두 배 가까이 넉넉하므로 서드파티 툴로 추가 축소할 필요가 전혀 없습니다.)*
2. 해당 공간은 포맷하지 않고 **검은색 '할당되지 않음' 상태 그대로** 두고 STEP 2로 넘어갑니다.

---

## STEP 2. BIOS 설정 및 Ubuntu `24.04 LTS` 설치

### 2-1. ASUS BIOS(`F2`) 핵심 설정 2가지
1. 부팅 USB를 꽂은 상태에서 Windows `다시 시작`을 누르고, 화면이 꺼지자마자 **`F2` 키를 연타**해 BIOS로 진입합니다 → 우측 하단 **`Advanced Mode (F7)`** 진입.
2. **Secure Boot 끄기 (NVIDIA 드라이버 설치 간소화):**
   - `Security` 탭 → `Secure Boot` → `Secure Boot Control`을 **`Disabled`** 로 변경 *(Windows Home에 암호화가 없으므로 꺼두는 것이 NVIDIA 그래픽 드라이버 설치 시 서명 오류나 파란 화면 없이 가장 깔끔합니다)*.
3. **내장 그래픽 메모리 점유 최소화 (`16GB` 온보드 RAM 최대 확보):**
   - `Advanced` 탭 → `UMA Frame Buffer Size`(항목이 있는 경우)를 `Auto`/`2G` 대신 **`512M`** 으로 변경 *(실측 보정: 선택지가 `1, 2, 3, 4`(GB)뿐이면 최솟값 `1`)* *(리눅스에서 쓸 수 있는 시스템 RAM을 `~15.2 GiB`까지 확보)*.
4. **`F10` (Save & Exit)** 를 눌러 저장함과 동시에 **`ESC` 키를 연타**해 부트 메뉴를 띄운 뒤 **`UEFI: <USB 이름>`** 을 선택해 부팅합니다.

### 2-2. GRUB 부팅 메뉴 및 수동 파티셔닝 설치
1. 검정색 GRUB 메뉴에서 **`Try or Install Ubuntu`** 선택
   - *(혹시라도 화면이 깜빡이거나 검은 화면에서 멈추면 재부팅 후 두 번째 줄인 **`Ubuntu (safe graphics)`** 로 진입하면 바로 해결됩니다.)*
2. 언어(`한국어` 또는 `English`), 키보드(`Korean - Korean (101/104-key compatible)`), Wi-Fi 연결 진행
3. 업데이트 및 기타 소프트웨어 화면에서 **체크박스 2개 모두 체크** (`Install third-party software for graphics and Wi-Fi hardware` 필수 체크)
4. **설치 형식(`Installation type`) — 가장 중요!**
   - `디스크 지우기`를 절대 고르지 말고 반드시 **`수동 파티션 설정 (Manual partitioning / Something else)`** 선택 후 `다음` 클릭
   - 목록에서 아까 비워둔 **`할당되지 않은 공간 (Free space, 약 142 GB)`** 을 클릭 → 왼쪽 아래 **`+`** 버튼 클릭:
     - 크기: 전체 그대로 (건드리지 않음)
     - 용도(`Used as`): **`Ext4 저널링 파일 시스템 (Ext4)`**
     - 마운트 위치(`Mount point`): **`/`** 선택 → `확인`
   - 하단 **`부트로더를 설치할 장치(Device for boot loader installation)`** 가 내장 NVMe 디스크(`/dev/nvme0n1`)로 되어 있는지 확인 *(기존 Windows EFI 파티션 `nvme0n1p1`은 포맷 체크가 안 된 상태 그대로 유지)*
   - 변경 내역 확인 창에서 **새로 만든 `ext4` 파티션 1개만 포맷**되는지 확인 후 설치 진행
5. 계정 생성 시 컴퓨터 이름(호스트 이름)은 온프레미스 자산 명명 규칙(`SKY-DC01`, `SKY-DB01`)에 맞춰 **`sky-ai01`** 로 입력 권장 *(우분투 설치 화면은 소문자만 허용하며, 자산 식별 대장·구성도에는 대문자 `SKY-AI01`로 표기)* → 설치 완료 후 재부팅 안내가 뜨면 `Enter`를 누르고 USB를 제거합니다.

---

## STEP 3. 시스템 자원 최대화 및 `RTX 4050` VRAM 독점 확보

우분투로 첫 부팅한 뒤 터미널(`Ctrl + Alt + T`)을 열어 **전력·커널·그래픽카드·메모리 스왑을 AI 전용 최대치**로 세팅합니다. *(만약 첫 부팅 직후 Wi-Fi 아이콘이 안 보이면 휴대폰을 USB 케이블로 연결해 'USB 테더링'을 켠 뒤 아래 3-1을 실행하면 최신 펌웨어가 깔리면서 Wi-Fi도 바로 살아납니다.)*

### 3-1. UTC 시간 고정, 최신 HWE 커널 · 필수 도구 일괄 설치

```bash
# 1. 프로젝트 전 구간 표준인 UTC 시간대 고정
sudo timedatectl set-timezone Etc/UTC

# 2. 패키지 최신화 및 HWE 커널·펌웨어·드라이버 도구·모니터링·문서 변환기·한글 폰트 설치
sudo apt-get update && sudo apt-get full-upgrade -y
sudo apt-get install -y \
  linux-generic-hwe-24.04 linux-firmware \
  ubuntu-drivers-common nvidia-prime power-profiles-daemon \
  systemd-zram-generator nvtop htop btop jq curl wget git \
  openssh-client rsync tcpdump ufw \
  python3-venv python3-pip python3-dev build-essential \
  pandoc fonts-noto-cjk fonts-nanum
```

### 3-2. NVIDIA 드라이버 설치 및 `RTX 4050` 6GB VRAM 전량 회수 설정

화면 출력은 내장 `Radeon 780M`에 맡기고 외장 `RTX 4050 (6GB)`은 오직 LLM 연산만 하도록 분리합니다.

```bash
# 1. 권장 최신 NVIDIA 공식 드라이버 자동 설치
sudo ubuntu-drivers install

# 2. On-Demand 모드 고정 (핵심: 우분투 화면·브라우저는 내장 그래픽 사용 → 외장 GPU VRAM 낭비 0MB!)
sudo prime-select on-demand
```

### 3-3. `142GB` 맞춤 디스크 회수(`+5.7GB`) + `8GB` 스왑파일 + `4GB zram` 설정

`142GB` 파티션에서 실가용 용량을 최대한 넓히기 위해 **`ext4` 기본 5% 예약 공간(`~7.1GB`)을 1%(`~1.4GB`)로 줄여 `5.7GB`를 즉시 회수**하고, `4GB zram`(압축 실효 ~8GB)과 **`8GB` 스왑파일**(총 가상메모리 `28GB`) 조합으로 SSD 공간과 메모리 안정성을 동시에 챙깁니다.

```bash
# 1. ext4 루트 예약 블록을 5% → 1%로 줄여 약 5.7GB 실가용 공간 추가 확보 + APT 설치 캐시 정리
sudo tune2fs -m 1 "$(findmnt -n -o SOURCE /)"
sudo apt-get clean
sudo snap set system refresh.retain=2 || true

# 2. 8GB 전용 스왑파일 생성 및 영구 등록 (zram 4GB와 합산 총 12GB 스왑 확보)
sudo swapoff -a || true
sudo rm -f /swapfile
sudo fallocate -l 8G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw,pri=10 0 0' | sudo tee -a /etc/fstab

# 3. 4GB 초고속 압축 메모리 스왑(zram, 우선순위 100) 추가 구성
sudo tee /etc/systemd/zram-generator.conf >/dev/null <<'EOF'
[zram0]
zram-size = 4096
compression-algorithm = zstd
swap-priority = 100
EOF

# 4. 평소에는 빠른 물리 RAM(LPDDR5X-7500)을 우선 쓰도록 swappiness=10 고정
sudo tee /etc/sysctl.d/99-skylogis-ai.conf >/dev/null <<'EOF'
vm.swappiness = 10
vm.vfs_cache_pressure = 50
EOF

# 5. 시스템 저널 로그 상한(1GB) 고정 후 재부팅!
sudo mkdir -p /etc/systemd/journald.conf.d
printf "[Journal]\nSystemMaxUse=1G\n" | sudo tee /etc/systemd/journald.conf.d/size.conf

sudo reboot
```

### 3-4. 재부팅 후 GPU · 메모리 · 디스크 정상 세팅 확인

재부팅 후 터미널에서 아래 명령어를 실행합니다(**200W 정품 어댑터 연결 상태**).

```bash
# NVIDIA 상시 대기 데몬 및 CPU 최고 성능 모드 활성화
sudo systemctl enable --now nvidia-persistenced
sudo powerprofilesctl set performance   # (실측 보정) sudo 필요
powerprofilesctl get                    # performance 확인

# 상태 확인
uname -r          # 6.11 이상 출력 확인
df -h /           # 전체 약 138~140G 중 가용(Avail) 약 110G 내외 확인
free -h           # Mem 약 15Gi 내외, Swap 약 11~12Gi(8G + zram 4G) 확인
nvidia-smi        # RTX 4050 Laptop GPU 인식 & Memory-Usage가 0~25MiB / 6144MiB 인지 확인!
```
> **핵심 체크:** `nvidia-smi` 하단 프로세스 목록이 비어 있거나 메모리 사용량이 `25MiB` 미만이면 **약 `5,850 MiB` 이상의 순수 VRAM 확보에 성공**한 것입니다!

---

## STEP 4. `Ollama` 설치 · 6GB VRAM 튜닝 및 로컬 LLM 모델 사전 적재

나중에 관제망 스위치에 연결해 인터넷을 끊어도 바로 동작하도록, **Wi-Fi가 연결된 지금 상태에서 `Ollama`와 모델들을 모두 미리 내려받아 고정**합니다.

### 4-1. `Ollama` 설치 및 6GB VRAM 최적화 서비스 설정

```bash
# 1. Ollama 공식 설치
curl -fsSL https://ollama.com/install.sh | sh

# 2. 보안(로컬 127.0.0.1 고정) 및 6GB VRAM 최적화 환경변수 오버라이드 적용
sudo mkdir -p /etc/systemd/system/ollama.service.d
sudo tee /etc/systemd/system/ollama.service.d/override.conf >/dev/null <<'EOF'
[Service]
# 외부 네트워크 포트 노출 원천 차단
Environment="OLLAMA_HOST=127.0.0.1:11434"
# 6GB VRAM 내 8K 컨텍스트 100% GPU 상주를 위한 핵심 튜닝
Environment="OLLAMA_FLASH_ATTENTION=1"
Environment="OLLAMA_KV_CACHE_TYPE=q8_0"
Environment="OLLAMA_NUM_PARALLEL=1"
Environment="OLLAMA_MAX_LOADED_MODELS=1"
Environment="OLLAMA_CONTEXT_LENGTH=8192"
Environment="OLLAMA_KEEP_ALIVE=30m"
EOF

sudo systemctl daemon-reload
sudo systemctl restart ollama
ss -tlnp | grep 11434   # 127.0.0.1:11434 만 떠 있는지 확인
```

### 4-2. 주력 및 보조 `8B` 모델 다운로드 & 전용 프로필 고정

`142GB` 공간 내에서 모델 3종이 차지하는 용량은 총 `~14.5GB`에 불과하므로 주력 `Qwen3-8B`와 한국어 보고서 특화 `EXAONE-3.5-7.8B`, 시스코 보안 특화 `Foundation-Sec-8B`를 모두 받아둡니다. *(주의: 아래처럼 `ollama pull`로 받아 `FROM <태그>`로 프로필을 만들면 가중치가 중복 복사되지 않아 용량이 절약됩니다. 만약 수동으로 `.gguf` 파일을 직접 내려받아 `ollama create`를 쓴 경우에는 등록 직후 원본 `.gguf` 파일을 지워야 용량이 2배로 차지하지 않습니다.)*

```bash
# 1. 기본 모델 다운로드 (Wi-Fi 환경에서 진행, 총 약 14.5 GB)
ollama pull qwen3:8b
ollama pull exaone3.5:7.8b
# (실측 보정) 가이드 원본의 hf.co/fdtn-ai/Foundation-Sec-8B-Instruct-GGUF 저장소는 없음 → 1.1 버전 사용
ollama pull huggingface.co/fdtn-ai/Foundation-Sec-1.1-8B-Instruct-Q4_K_M-GGUF

# 2. 하늘로지스 보안 분석용 고정 프로필(온도 0.1, 스레드 8, 컨텍스트 8192) 생성
mkdir -p ~/skylogis-ai/models && cd ~/skylogis-ai/models

cat <<'EOF' > Modelfile.qwen3-sec
FROM qwen3:8b
PARAMETER temperature 0.1
PARAMETER num_ctx 8192
PARAMETER num_thread 8
PARAMETER num_gpu 99
EOF
ollama create skylogis-qwen3:8b -f Modelfile.qwen3-sec

cat <<'EOF' > Modelfile.exaone-ko
FROM exaone3.5:7.8b
PARAMETER temperature 0.1
PARAMETER num_ctx 8192
PARAMETER num_thread 8
PARAMETER num_gpu 99
EOF
ollama create skylogis-exaone:7.8b -f Modelfile.exaone-ko

# (실측 보정) Foundation-Sec GGUF에는 채팅 템플릿이 없어(TEMPLATE {{ .Prompt }}) 문장 이어쓰기로 동작한다.
# Modelfile.foundation-sec에 Llama 3.1 채팅 TEMPLATE, stop <|eot_id|>·<|start_header_id|>,
# num_gpu 99, num_ctx 8192, num_thread 8, temperature 0.1을 넣고 skylogis-fsec:8b로 만든다.
# TEMPLATE 원문 [미기록]: ~/skylogis-ai/models/에는 Modelfile.foundation-sec 파일이 없다(12/04 ls: exaone-ko, qwen3-sec 2개뿐).
# 등록된 프로필에서 꺼내 옮겨 적을 것:  ollama show skylogis-fsec:8b --modelfile   (FROM 줄은 장비 경로라 제외)
# ollama create skylogis-fsec:8b -f Modelfile.foundation-sec

# 3. 등록된 로컬 모델 목록 및 GPU 100% 상주 테스트
ollama list
curl -s http://127.0.0.1:11434/api/generate -d '{
  "model": "skylogis-qwen3:8b",
  "prompt": "Log4Shell(CVE-2021-44228) 초기 침투 시 확인해야 할 핵심 웹/시스템 로그 3가지를 한 줄씩 요약해줘.",
  "think": false,
  "stream": false
}' | jq -r '.response'

ollama ps   # PROCESSOR 항목이 "100% GPU" (또는 90%+ GPU)로 찍히는지 확인!
```

---

## STEP 5. Python 분석 파이프라인 및 `Streamlit` 대시보드 환경 구축

역시 인터넷이 연결된 상태에서 파이프라인(`DuckDB` 16스레드 전처리 + `Streamlit` 대시보드 + 보고서 변환)에 필요한 모든 Python 패키지를 전용 가상환경에 설치합니다.

```bash
# 1. 작업 디렉터리 구조 생성 (DuckDB 대용량 정렬용 임시 폴더 tmp 포함)
# (실측 보정) data/s3_logs는 사용하지 않음 — AI 입력은 Wazuh alerts.json·archives.json뿐 (D-31, D-53)
mkdir -p ~/skylogis-ai/{data/s3_logs,data/wazuh_logs,data/forensics,data/tmp,src,reports,templates,.streamlit}
cd ~/skylogis-ai

# 2. Python 가상환경 생성 및 필수 라이브러리 설치 (가벼운 순수 분석·시각화·검증 스택)
python3 -m venv .venv
source .venv/bin/activate
pip install --upgrade pip wheel
pip install \
  duckdb polars pyarrow \
  pydantic requests httpx \
  streamlit plotly altair \
  jinja2 markdown pymdown-extensions python-docx \
  oletools regex

# 3. Streamlit 보안·오프라인 고정 설정 (외부 텔레메트리 차단 & 로컬 127.0.0.1 전용 바인딩)
cat <<'EOF' > ~/skylogis-ai/.streamlit/config.toml
[server]
address = "127.0.0.1"
port = 8501
headless = true

[browser]
gatherUsageStats = false
EOF
```

> **`142GB` 용량 유지 수칙 2가지 (코드 작성 및 데이터 반입 시 참고):**
> 1. `DuckDB` 연결 초기화 시 `SET threads=16; SET memory_limit='8GB'; SET temp_directory='~/skylogis-ai/data/tmp'; SET max_temp_directory_size='15GB';`를 지정해 비정상 쿼리로 임시 파일이 무한 증식하는 것을 막습니다.
> 2. 추후 패키지 3(단말·메모리 포렌식) 진행 시 수십 GB에 달하는 디스크/메모리 통짜 이미지(`.E01`, `.raw`) 원본 대신 `EZ Tools`·`Volatility 3`에서 추출한 **결과 CSV·텍스트 파일(수십 MB)** 만 `data/forensics/`에 반입합니다.

---

## STEP 6. 네트워크 모드 전환 스크립트 생성 (`평소 개발용 Wi-Fi` ↔ `관제망 스위치 직결 격리 모드`)

집이나 준비 단계에서는 Wi-Fi로 코드를 수정·패키지 설치를 하고, **교육장에서 관제망 L2 스위치(`10.20.40.0/24`)에 USB 유선랜으로 연결해 실제 로그를 분석·시연할 때는 명령어 하나로 즉시 외부 인터넷이 완전히 차단된 격리 모드로 전환**되도록 전환 스크립트 2개를 만들어 둡니다.

```bash
mkdir -p ~/skylogis-ai/scripts

# [스크립트 1] 관제망 L2 스위치 유선 직결 격리 모드 진입 (enable_soc_mode.sh)
cat <<'EOF' > ~/skylogis-ai/scripts/enable_soc_mode.sh
#!/usr/bin/env bash
set -euo pipefail

# USB 유선랜 인터페이스 자동 감지 (enx... 또는 eth... / enp...)
ETH_IF=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(enx|eth|enp)' | head -n 1 || true)
if [ -z "$ETH_IF" ]; then
  echo "[오류] USB 유선랜 어댑터가 인식되지 않았습니다. 어댑터를 꽂고 다시 실행하세요."
  exit 1
fi

echo "[1/4] Wi-Fi 무선랜 물리 차단 중..."
sudo nmcli radio wifi off

echo "[2/4] 유선 인터페이스($ETH_IF)에 관제망 고정 IP 10.20.40.20/24 (게이트웨이 없음) 설정 중..."
sudo nmcli dev set "$ETH_IF" managed no || true
sudo ip addr flush dev "$ETH_IF"
sudo ip addr add 10.20.40.20/24 dev "$ETH_IF"
sudo ip link set "$ETH_IF" up

echo "[3/4] UFW 방화벽 격리 적용 (외부 통신 전면 차단, Wazuh 10.20.40.10:22/443 및 NTP 10.20.40.1:123만 허용)..."
sudo ufw --force reset
sudo ufw default deny incoming
sudo ufw default deny outgoing
sudo ufw allow out on lo
sudo ufw allow in on lo
# Wazuh VM SSH(alerts.json 수집용) 및 Wazuh 대시보드 화면 비교용(443) 허용
sudo ufw allow out on "$ETH_IF" to 10.20.40.10 port 22 proto tcp
sudo ufw allow out on "$ETH_IF" to 10.20.40.10 port 443 proto tcp
# 온프레미스 단일 NTP 기준원(pfSense 10.20.40.1) 시간 동기화 허용
sudo ufw allow out on "$ETH_IF" to 10.20.40.1 port 123 proto udp
sudo ufw --force enable

echo "[4/4] 관제망 격리 모드 전환 완료!"
ip -br addr show "$ETH_IF"
sudo ufw status verbose
EOF

# [스크립트 2] 개발·패키지 설치용 일반 Wi-Fi 온라인 복귀 모드 (enable_online_mode.sh)
cat <<'EOF' > ~/skylogis-ai/scripts/enable_online_mode.sh
#!/usr/bin/env bash
set -euo pipefail

ETH_IF=$(ip -o link show | awk -F': ' '{print $2}' | grep -E '^(enx|eth|enp)' | head -n 1 || true)
if [ -n "$ETH_IF" ]; then
  sudo ip addr flush dev "$ETH_IF" || true
  sudo nmcli dev set "$ETH_IF" managed yes || true
fi

sudo ufw --force disable
sudo nmcli radio wifi on
echo "[완료] 일반 Wi-Fi 온라인 모드로 복귀했습니다."
EOF

chmod +x ~/skylogis-ai/scripts/enable_soc_mode.sh ~/skylogis-ai/scripts/enable_online_mode.sh
```

### (실측 보정, D-46) 스크립트 없이 개발용 동시 연결 + 상시 UFW로 운영하기

구축·개발 단계에서는 매번 스크립트를 전환하지 않고, 노트북 A·B 호스트와 동일하게 **유선(게이트웨이·DNS 없음) + Wi-Fi 동시 연결**과 **상시 UFW 규칙**을 적용한다(`net.ipv4.ip_forward = 0`, 공유·브리지 금지 — `safety-checklist.md` S-05 준수).

1. **유선랜 IPv4 고정 (Ubuntu 설정 → 네트워크 → 유선 → IPv4):**
   - 방식 `수동`, 주소 `10.20.40.20`, 넷마스크 `255.255.255.0`, **게이트웨이·DNS 비움**, **"이 연결을 해당 네트워크의 리소스에만 사용"**(`never-default`) 체크.
2. **상시 UFW 적용** (인터페이스명은 `ip route`로 확인 — 실측 장비는 유선 `enx00e04c59a387`, Wi-Fi `wlp3s0`):

```bash
sudo -v && \
sudo ufw --force reset && \
sudo ufw default deny incoming && \
sudo ufw default deny outgoing && \
sudo ufw allow in on lo && \
sudo ufw allow out on lo && \
sudo ufw allow out on <USB_ETH_IF> to 10.20.40.10 port 22 proto tcp && \
sudo ufw allow out on <USB_ETH_IF> to 10.20.40.10 port 443 proto tcp && \
sudo ufw allow out on <USB_ETH_IF> to 10.20.40.1 port 123 proto udp && \
sudo ufw allow in on <WIFI_IF> to any port 22 proto tcp && \
sudo ufw allow out on <WIFI_IF> && \
sudo ufw --force enable && \
sudo ufw status verbose
```

- 원격 SSH 접속 없이 노트북에서 직접 작업한다면 `<WIFI_IF>` `22/tcp` 인바운드 줄은 생략한다.
- UFW 적용 후 관제망 ICMP는 차단되므로 Wazuh 통신 확인은 `ping` 대신 `curl -kI https://10.20.40.10` 또는 `scp`로 한다.
- **분석·시연 시:** Wi-Fi를 끄면 관제망 3개 포트만 남는 격리 상태가 된다(증적 화면에서 Wi-Fi 규칙까지 제거할 경우 `<WIFI_IF>` 규칙 2건을 삭제하거나 위 `enable_soc_mode.sh`를 실행).

### 관제망 스위치 연결 후 Wazuh 로그 수집(`scp`) 명령어 예시
관제망 L2 스위치에 USB 유선랜을 꽂고 `~/skylogis-ai/scripts/enable_soc_mode.sh`를 실행한 뒤, 아래와 같이 Wazuh VM(`10.20.40.10`)에서 통합 알람 로그를 가져옵니다 *(관제 담당자에게 Wazuh VM의 읽기 가능 계정명 확인)*.

```bash
# 1. 관제망 연결 확인 및 Wazuh 통합 알람 로그 가져오기
# 계정은 00-ssot/accounts-registry.md §4의 SKY-SIEM01 AI 수집 계정
scp <WAZUH_SSH_USER>@10.20.40.10:/var/ossec/logs/alerts/alerts.json ~/skylogis-ai/data/wazuh_logs/

# 2. 브라우저에서 좌측 탭에는 기존 Wazuh 대시보드(https://10.20.40.10),
#    우측 탭에는 로컬 AI 대시보드(http://127.0.0.1:8501)를 나란히 띄워 비교 시연 가능!
```

---

## STEP 7. 구축 완료 최종 점검 체크리스트 (7항목) & 트러블슈팅

모든 설치를 마친 뒤 아래 7개 항목이 모두 통과하면 구축이 완벽히 끝난 것입니다.

- [ ] **1. 멀티부팅 정상 작동:** 전원 켠 직후 `ESC` 부트 메뉴(또는 GRUB)로 Ubuntu `24.04`와 기존 Windows 11 Home 양쪽 모두 정상 부팅되며 시계가 틀어지지 않음 (`timedatectl` → `Time zone: Etc/UTC`).
- [ ] **2. 디스크 · 메모리 여유:** `df -h /`에서 루트 파티션 전체 약 `138~140G`(모델 3종 설치 후에도 여유 **`85~95G+`**), `free -h`에서 RAM 약 `15Gi`, Swap 약 `12Gi`(`8G + zram 4G`) 확인.
- [ ] **3. GPU VRAM 독점 확보:** 200W 어댑터 연결 상태에서 `nvidia-smi` 실행 시 유휴 VRAM 사용량이 `30 MiB` 미만임 (`prime-select query` 결과가 `on-demand`).
- [ ] **4. 오프라인 추론 속도:** Wi-Fi를 끈 상태(`nmcli radio wifi off`)에서 `ollama run skylogis-qwen3:8b --verbose "보안 테스트"` 실행 시 정상 한국어 응답 및 `eval rate` 약 **`28 ~ 34 tokens/s`**, `ollama ps` **`100% GPU`** 확인.
- [ ] **5. 로컬 포트 보안:** `ss -tlnp | grep 11434` 결과가 `0.0.0.0`이 아닌 **`127.0.0.1:11434`** 로만 열려 있음.
- [ ] **6. Python · 한글 폰트 준비:** `source ~/skylogis-ai/.venv/bin/activate && python -c "import duckdb, streamlit, plotly, docx; print('OK')"` → `OK` 출력 및 `pandoc --version` 확인.
- [ ] **7. 관제망 격리 스크립트 동작:** USB 유선랜 연결 후 `~/skylogis-ai/scripts/enable_soc_mode.sh` 실행 시 `10.20.40.20/24`가 잡히고 `10.20.40.10`(Wazuh)과 통신 가능.

### 자주 겪는 문제 즉시 해결법 (Troubleshooting)
1. **설치 USB 부팅 시 검은 화면에서 멈춤:** 재부팅 후 GRUB 메뉴에서 `Ubuntu (safe graphics)` 선택해 설치 완료 → STEP 3-2의 `sudo ubuntu-drivers install` 수행 후 재부팅하면 정상 해상도로 작동합니다.
2. **`nvidia-smi`에서 Xorg/gnome-shell이 VRAM을 500MB 이상 먹고 있음:** `sudo prime-select on-demand` 실행 후 **반드시 재부팅(`sudo reboot`)** 해야 내장 `Radeon 780M`으로 화면 출력이 넘어갑니다(단, 외부 모니터를 HDMI 포트에 꽂으면 물리 배선상 RTX 4050이 켜지므로 분석 시에는 노트북 자체 화면이나 좌측 USB4 포트를 사용하세요!).
3. **추론 속도가 갑자기 `10~15 tok/s` 이하로 느려짐:** ① 200W 정품 어댑터가 빠져 배터리/PD 충전 상태인지 확인, ② `powerprofilesctl get`이 `power-saver`로 되어 있다면 `powerprofilesctl set performance` 실행, ③ `ollama ps`에서 컨텍스트 과다로 CPU 비율(`70% GPU / 30% CPU` 등)이 섞였는지 확인(`num_ctx 8192` 이하 유지).
