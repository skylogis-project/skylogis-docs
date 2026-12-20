# 로컬 LLM 노드(SKY-AI01) 구축 실측 기록

> **담당:** R-AI · **코드:** `skylogis-ai-legacy` 레포 `ai/`(노트북 노드, 장비 작업 폴더 `~/skylogis-ai/`) · **근거:** [`local-llm-setup-guide.md`](local-llm-setup-guide.md) · **상태:** 이전 구조(노트북 C `SKY-AI01`, Ollama) 실측 기록. 원본 "07 로컬 LLM 구축 실측 기록"(기준일 2026-12-04 기록)이며 본문은 기록 그대로 두고, 가이드에는 실측 보정으로 반영했다. §6-3 상시 트리아지 실측(2026-12-07~08)까지가 이 노드의 마지막 기록이다. 2026-12-09 재설계 뒤 분석은 새 AI 서버(로컬 `oMLX`)로 옮겨졌고 그 실측은 [`ai-server-live-analysis.md`](ai-server-live-analysis.md) §7에 있다 (현행 구조 확인 기준일 2026-12-17)

- 기준 문서: [`local-llm-setup-guide.md`](local-llm-setup-guide.md) (원본 06 가이드라인 V1.0)
- 장비: FA401UU-RG032 (RTX 4050 Laptop 6GB), Ubuntu 24.04 멀티부팅
- 기록일: 2026-12-04 (작업 폴더·가상환경·관제망 전환 스크립트 생성까지 진행한 시점)
- 용도: 구축 완료 후 가이드 개정 시 반영할 실측값·차이점 모음. **미확인 항목은 "미확인"으로 표시**

---

## 1. 초기 세팅 (STEP 0~3) 실제 진행 내용

| 항목 | 가이드 | 실제 / 비고 |
|---|---|---|
| BIOS UMA Frame Buffer | `512M` | 선택지가 `1, 2, 3, 4`(GB)뿐이라 512M 없음 → 최솟값 `1` 선택 안내. 실제 설정값은 미확인 |
| 호스트 이름 | `skylogis-ai-node` | `sky-ai01` 사용 (온프레미스 명명 규칙 `SKY-DC01`/`SKY-DB01`에 맞춤). 설치 후 `hostnamectl set-hostname`으로 변경 가능 |
| 설치 화면 "Active Directory 사용" | 언급 없음 | 체크하지 않음 (독립 장비, 관제망 격리 예정) |
| 설치 화면 시간대 | 언급 없음 | 어느 값이든 무관. STEP 3-1에서 `Etc/UTC`로 덮어씀 |
| 라이브 USB의 Windows C: 드라이브 | 언급 없음 | 언마운트해도 dock 아이콘은 남음(라이브 세션 한정). 데이터 영향 없음 |
| `/swapfile` fstab 등록 | `grep -q ... \|\| echo ... \| sudo tee -a` | 정상 추가됨 (`/swapfile none swap sw,pri=10 0 0`) |
| 설치 프로그램 기본 스왑 `/swap.img` | 언급 없음 | **가이드에 없는 4GB 스왑이 추가로 존재** (아래 §2). 제거 여부 미결정 |
| SSH 접속 | `openssh-client`만 있음 | 작업용 PC에서 접속하려면 `openssh-server` 필요. 관제망 격리 모드(UFW `default deny incoming`)에서는 막힘 |

## 2. 리소스 실측값

### STEP 3 완료 시점 (모델 설치 전)

| 항목 | 가이드 기준 | 실측 |
|---|---|---|
| 커널 | 6.11 이상 | `7.0.0-44-generic` |
| 디스크 (`/dev/nvme0n1p5`) | 전체 약 138~140G, 가용 약 110G | 전체 `140G`, 사용 `20G`, 가용 `119G` |
| 메모리 | 약 15Gi | `14Gi` (사용 2.0Gi, 가용 12Gi) |
| 스왑 | 약 11~12Gi (8G + zram 4G) | **`15Gi`** = `/swap.img` 4G(우선순위 -1) + `/swapfile` 8G(10) + zram 4G(100). 사용량 0B |
| GPU | RTX 4050 인식, VRAM 25MiB 미만 | 인식됨, `11MiB / 6141MiB` (Xorg 4MiB) |
| 드라이버 | - | NVIDIA 620.73.04, CUDA UMD 13.5 |
| zram | 4G | 4G, 알고리즘 zstd (정상) |

### 모델 (Ollama)

| 모델 | 크기 | 비고 |
|---|---|---|
| `qwen3:8b` | 5.2 GB | 원본 |
| `exaone3.5:7.8b` | 4.8 GB | 원본 |
| `huggingface.co/fdtn-ai/Foundation-Sec-1.1-8B-Instruct-Q4_K_M-GGUF` | 4.9 GB | 보안 특화 보조 |
| `skylogis-qwen3:8b` / `skylogis-exaone:7.8b` / `skylogis-fsec:8b` | 5.2 / 4.8 / 4.9 GB 표기 | 원본과 가중치 공유 (디스크 이중 사용 없음). 분석에는 원본 말고 `skylogis-*` 태그만 사용 |

## 3. 가이드와 달랐던 점 / 오류 및 대응

### 3-1. `nvidia-persistenced` enable 불가
- `sudo systemctl enable --now nvidia-persistenced` → "The unit files have no installation config ..." 메시지 (오류 아님, static unit).
- `nvidia-smi`에서 `Persistence-M: Off`. 서비스 동작 여부·재부팅 후 자동 시작 여부는 **미확인**.
- 재부팅 후 확인 (2026-12-04): `systemctl is-active` → **`active`** (자동 시작됨), 그러나 `nvidia-smi --query-gpu=persistence_mode` → **`Disabled`**. 데몬은 켜져 있으나 Persistence Mode 자체는 꺼진 상태 (Ubuntu 패키지 기본 실행 옵션 영향으로 추정, 미확인).
- 결정: **그대로 둠.** Ollama가 모델을 30분간 VRAM에 유지하므로 체감 차이가 없고, 하이브리드 그래픽에서 켜면 dGPU가 절전 상태로 들어가지 못함.

### 3-2. `powerprofilesctl set performance` 권한 거부
- `Not Authorized: org.freedesktop.UPower.PowerProfiles.switch-profile` — 가이드의 `|| true` 때문에 실패가 숨겨져 **실제로는 미적용**.
- 대응: `sudo powerprofilesctl set performance` 후 `powerprofilesctl get` → **`performance` 확인, 재부팅 후에도 유지 (2026-12-04)**.

### 3-3. Foundation-Sec 모델 pull 실패
- 가이드 명령 `ollama pull hf.co/fdtn-ai/Foundation-Sec-8B-Instruct-GGUF:Q4_K_M`
  - 오류 1: `realm host "huggingface.co" does not match original host "hf.co"`
  - `huggingface.co/...`로 바꿔도 오류 2: `401 Invalid username or password` (해당 저장소가 Hugging Face에 존재하지 않음, 인증 문제 아님)
- 확인한 `fdtn-ai` 저장소 중 Instruct + Q4_K_M 후보: `Foundation-Sec-1.1-8B-Instruct-Q4_K_M-GGUF` (파일 `foundation-sec-1.1-8b-instruct-q4_k_m.gguf` 1개, 공개)
- 실제 사용한 명령: `ollama pull huggingface.co/fdtn-ai/Foundation-Sec-1.1-8B-Instruct-Q4_K_M-GGUF` (성공, 태그 `:latest`)
- 가이드의 `Foundation-Sec-8B`(1.0)와 다른 **1.1 버전**을 받은 점에 유의.
- 실측 (2026-12-04, `num_gpu` 미지정, 원본 태그 그대로): `ollama ps` `5.7 GB`, **`14%/86% CPU/GPU`**, 컨텍스트 8192, eval rate `31.29 tok/s`(188토큰), load `6.62s`.
- `"test"` 입력에 대화 응답이 아니라 `= input(...)`로 이어지는 Python 코드를 생성 → **채팅 템플릿이 적용되지 않고 문장 이어쓰기로 동작한 것으로 추정**.
- 원인 확인: `ollama show --modelfile` → `TEMPLATE {{ .Prompt }}` (HF GGUF에 채팅 템플릿 없음).
- 해결: `Modelfile.foundation-sec` 작성 — Llama 3.1 채팅 TEMPLATE + `stop <|eot_id|>`, `<|start_header_id|>` + `num_gpu 99`, `num_ctx 8192`, `num_thread 8`, `temperature 0.1` → `ollama create skylogis-fsec:8b`. Log4Shell 질문에 CVE-2021-44228을 포함한 정상 2문장 응답, `100% GPU` 확인. (**가이드에 없는 프로필**)

### 3-4. 가이드 Modelfile 그대로면 GPU 100% 상주 안 됨 (가장 큰 차이)
- 가이드 전제: 컨텍스트 8192에서 `100% GPU` 상주.
- 실측 (`skylogis-qwen3:8b`, `num_gpu` 미지정):
  - `ollama ps`: `6.0 GB`, **`18%/82% CPU/GPU`**, 컨텍스트 8192
  - 로그: `offloaded 32/37 layers to GPU`, `CUDA0: 4692 MiB used, 1031 MiB free` → Ollama 자동 배치가 VRAM을 약 1GB 남기고 5개 층을 CPU로 보냄
  - KV 캐시 `612 MiB` (q8_0 적용 확인), 모델 로드 중 `nvidia-smi` `4831 / 6141 MiB`
  - systemd 환경변수(`OLLAMA_FLASH_ATTENTION=1` 등)는 모두 정상 적용된 상태였음
- 요청 옵션 `"options":{"num_gpu":99}`로 시험 → `ollama ps`: `5.6 GB`, **`100% GPU`**
- 이후 장비의 두 Modelfile(`Modelfile.qwen3-sec`, `Modelfile.exaone-ko`)에 `PARAMETER num_gpu 99`를 추가하고 `ollama create`로 재생성. (**가이드 Modelfile과 다른 부분**)
- `num_gpu` 없이 EXAONE을 시험한 값은 없음 (EXAONE은 `num_gpu 99` 적용 상태에서만 측정).

## 4. 성능 실측 (고정 프로필, `num_gpu 99` 적용 후)

| 모델 | ollama ps SIZE | PROCESSOR | 컨텍스트 | eval rate | 가이드 기준 |
|---|---|---|---|---|---|
| `skylogis-qwen3:8b` | 5.6 GB | 100% GPU | 8192 | **35.00 tok/s** (출력 1636토큰) | 28~34 tok/s |
| `skylogis-exaone:7.8b` | 5.2 GB | 100% GPU | 8192 | **40.14 tok/s** (출력 26토큰, 짧은 응답이라 참고치) | - |
| `skylogis-fsec:8b` | 5.3 GB | 100% GPU | 8192 | **38.39 tok/s** (출력 69토큰, load 2.60s) | - |

- Qwen3는 `ollama run`에서 영어 `Thinking...` 사고 과정이 길게 출력됨. API는 `"think": false`, 대화창은 `/set nothink`.
- 로드 시간: EXAONE 첫 로드 `load duration 4.78s`.

## 5. 출력 품질 메모 (Qwen3 8B)
- Log4Shell 초기 침투 로그 3가지 질문 → 한국어로 응답했으나 핵심인 `${jndi:ldap://...}` 문자열을 언급하지 않고 일반적인 내용 위주. "로그4Shell" 표기 어색.
- `보안 테스트` 설명에서 "네트바이트" 등 오기 확인.
- 시사점: 모델 기억에 의존한 답은 정확도가 낮으므로 실제 로그 원문을 함께 주고 해석시키는 방식이 필요. 결과는 원문 로그로 검증.

## 5-1. 작업 폴더·가상환경·스크립트 생성 (가이드 그대로 진행, 명령 변경 없음)

| 항목 | 결과 |
|---|---|
| 작업 디렉터리 구조 (`~/skylogis-ai/{data/*,src,reports,templates,.streamlit}`) | 명령 실행 완료. 폴더 생성 확인 출력은 없음 |
| Python 가상환경 `.venv` + `pip install` (duckdb, polars, streamlit 등) | 프롬프트에 `(.venv)` 활성화 확인. 설치 오류 보고 없음, 패키지별 버전·설치 소요시간은 미확인 |
| Streamlit `config.toml` (127.0.0.1:8501, 텔레메트리 off) | 작성 완료. `cat` 확인 결과는 미확인 |
| `scripts/enable_soc_mode.sh` (1495 B), `enable_online_mode.sh` (381 B) | 생성 및 `chmod +x` 확인 (`-rwxrwxr-x`, 가이드의 `-rwxr-xr-x`와 달리 그룹 쓰기 포함, umask 때문이며 영향 없음) |

- 두 스크립트는 **생성만 했고 실행은 하지 않음**. 동작 검증(USB 유선랜 인식, 고정 IP, UFW 규칙, Wi-Fi 차단)은 미확인.
- 사전 확인 사항: SSH로 접속한 상태에서 `enable_soc_mode.sh`를 실행하면 Wi-Fi 차단과 수신 전체 차단으로 세션이 끊김 (노트북 직접 조작 필요). USB 유선랜 어댑터가 없으면 `[오류]` 후 종료.

## 6. 기타 관찰
- `nvidia-smi`의 `Pwr:Usage/Cap`이 유휴에서 `590W / 55W`로 표시됨 (표시 이상으로 판단, 부하 시 정상 범위 여부 미확인).
- 메모리 `14Gi`가 가이드 목표(약 15Gi)보다 낮음. BIOS UMA 설정 영향으로 추정하나 UMA 실제 설정값 미확인.
- 2026-12-04 결정: AI 입력에서 S3 제외(Wazuh `alerts.json` 단일, 05 개정 이력 참고) → 가이드 STEP 5에서 만든 `~/skylogis-ai/data/s3_logs/`는 사용하지 않음(빈 폴더라 그대로 둬도 무방).

## 6-1. 추가 확인 (2026-12-05, 장비 화면 기준)

| 항목 | 확인 내용 |
|---|---|
| `~/skylogis-ai/models/` | `Modelfile.exaone-ko`(113 B), `Modelfile.qwen3-sec`(107 B) 2개. 둘 다 `temperature 0.1`, `num_ctx 8192`, `num_thread 8`, `num_gpu 99`. **`Modelfile.foundation-sec` 파일은 없음** → `skylogis-fsec:8b` 템플릿은 `ollama show skylogis-fsec:8b --modelfile`로 확인 필요 (미확인) |
| OS 계정 | `SKY-AI01` 계정·호스트명 `sky-ai01` |
| Wazuh 접속 계정 | `skysiem` (Wazuh VM 관리자 계정, OS 호스트명 `skysiem`), 비밀번호 인증 |
| `alerts.json` 권한 | `-rw-r----- wazuh wazuh` → `sudo usermod -aG wazuh skysiem` 후 재로그인해 읽기 성공 (첫 시도는 `<skysiem>` 꺾쇠 입력으로 bash 문법 오류) |
| 수집 결과 | `scp skysiem@10.20.40.10:/var/ossec/logs/alerts/alerts.json ~/skylogis-ai/data/wazuh_logs/` → 16MB, 11.1MB/s, 로컬 권한 `-rw-r-----` |
| 남은 결정 | ~~O-11~~ → D-44 확정: 전용 읽기 계정 `alertfetch` 신설 (`wazuh` 그룹, sudo 없음, SSH 키 인증). `scp alertfetch@10.20.40.10:…`로 전환 예정 |

## 6-2. 추가 확인 — 개발용 관제망·Wi-Fi 동시 연결 및 상시 UFW 적용 (2026-12-07, D-46)

구축·개발 편의성을 위해 `enable_soc_mode.sh` 수동 전환 대신 USB 유선랜 무-게이트웨이 고정 + Wi-Fi 동시 연결과 상시 UFW 호스트 방화벽을 적용하고 검증했다.

| 항목 | 확인 내용 |
|---|---|
| 인터페이스 | USB 유선랜 `enx00e04c59a387` (`10.20.40.20/24`, `metric 100`, 게이트웨이·DNS 없음), Wi-Fi `wlp3s0` (`default` 경로 단독, `metric 600`) |
| 중계 차단 (S-05) | `sysctl net.ipv4.ip_forward` → `0` 확인 |
| UFW 상시 규칙 | 기본 `deny incoming`/`deny outgoing`, `lo` in/out, `enx00e04c59a387` out `10.20.40.10:22/tcp`·`10.20.40.10:443/tcp`·`10.20.40.1:123/udp`, 개발용 `wlp3s0` in `22/tcp`(원격 SSH 유지)·`wlp3s0` out 허용 |
| 관제망 통신 (UFW 적용 전/후) | 적용 전 `ping -c 2 10.20.40.10` 2/2 수신(`2.54~5.24 ms`). 적용 후 `curl -kI https://10.20.40.10` → `HTTP/1.1 302 Found`, `osd-name: skysiem`, `location: /app/login?`, `Date: 2026-12-07T02:29:28Z` (UTC 일치) |
| 인터넷·로컬 LLM 통신 (UFW 적용 후) | `curl -I https://pypi.org` → `HTTP/2 200`, `curl -s http://127.0.0.1:11434/api/tags` 정상 JSON 응답, 원격 SSH 세션 유지 확인 |
| 분석·시연 시 격리 | Wi-Fi OFF로 관제망 단독 격리 전환(필요 시 `wlp3s0` UFW 규칙 2건 삭제 또는 `enable_soc_mode.sh` 병행) |

## 6-3. 상시 트리아지 배포 실측 (2026-12-07~08 KST, D-53)

설계와 미결 사항은 이전 구조 기록 `git show 5a8e068:04-ai/ai-anomaly-timeline-module.md` §4.1.1. 시각은 UTC.

| 항목 | 확인 내용 |
|---|---|
| SIEM 전체 수신 기록 | `2026-12-07T10:43Z` `logall_json yes` 적용(설정 백업 후 `wazuh-analysisd -t` 통과, 에이전트 5개 `Active`, `alertfetch` 읽기 확인) |
| 파일 크기 (`2026-12-07T15:08Z`) | `alerts.json` 25.7MB(당일 누적), `archives.json` 66.7MB(적용 후 약 4.4시간) → 하루 약 360MB 추정. SIEM 디스크 사용 66%(여유 13G) |
| 배포 방식 | AI 노드는 GitHub 접근이 없어 git bundle·patch를 터미널로 전달. 패키지 미설치라 `PYTHONPATH=ai/src` 필요(서비스 유닛에 포함) |
| 테스트 | `pytest` 130 passed (개발 PC·`SKY-AI01`) |
| 첫 1회 실행 | `triage --once` 34초, 패턴 3개 판정. `alerts` 8.39MB·3,030줄, `archives` 8.39MB·3,121줄 읽기, 오류 0 |
| 서비스 | `skylogis-ai-triage.service` enabled, `2026-12-07T15:17:15Z` 시작. 10초 주기, 사이클당 3패턴 |
| 1시간 결과 | 패턴 1,022개, `의심` 986 · `정상` 26 · `판단 불가` 10(Guard 강등). 최다 패턴은 `67027` 프로세스 생성(level 3) 673개(명령줄별로 갈라짐) |
| LLM | 호출 1,024회, 판정 평균 2.38s·p95 3.68s(`skylogis-gemma4:e4b`). 모델 스스로의 도구 호출 2회. ATT&CK 허용목록 밖 ID 삭제 353건 |
| 시간별 요약 | `outputs/triage-20261207T15Z.json` 생성 확인 |
| 재시작 | `2026-12-07T16:29:36Z` `kill -9` → 30초 후 자동 재시작(`NRestarts=1`), 오프셋 이어받기. SIEM `alerts.json` 대비 DB 누락은 아래 결함 1의 1건뿐 |
| SIEM 부하 | AI 노드발 sshd 로그인 경보 `5715`: 가동 시간대 1건(ControlMaster 재사용) |

**실운영에서 발견해 고친 결함** (`skylogis-ai` 커밋 `2683a9e`)

1. Wazuh가 레지스트리 경보(`594`)의 원시 바이트를 UTF-8이 아닌 채로 넘긴다. 수집기는 해당 경보 1건(`2026-12-07T08:20:37Z`)을 버렸고, 전체 분석 `all` 재실행은 매번 `UnicodeDecodeError`(rc=5)로 실패했다. → 대체 문자로 읽도록 수정. 이미 버린 1건은 다시 넣지 않음.
2. `__PSScriptPolicyTest_` 임시 파일명에 숫자가 없으면 정규화되지 않아 패턴이 따로 갈라졌다. → 전용 정규화 규칙 추가.

## 7. 아직 하지 않은 확인 (구축 완료 시 채울 것)
- [x] `/swap.img`(4G) 제거 여부 → **유지** (우선순위 -1이라 사실상 미사용, 디스크 여유 충분)
- [x] `nvidia-persistenced` 재부팅 후 → 서비스 `active`, persistence_mode `Disabled` (그대로 둠, §3-1)
- [x] `powerprofilesctl get` → `performance` (재부팅 후에도 유지 확인)
- [x] `ss -tlnp | grep 11434` → `127.0.0.1:11434`만 LISTEN
- [x] Foundation-Sec `ollama ps` → `14%/86% CPU/GPU`, 31.29 tok/s (§3-3 참고, 템플릿 문제 의심)
- [x] Wi-Fi 끈 상태 추론 → `skylogis-exaone:7.8b` 정상 응답 (터미널 한글 입력기 미설정이라 영어 질문 + "Answer in Korean"으로 확인)
- [x] `import duckdb, streamlit, plotly, docx` → OK, 버전 목록은 장비 `~/skylogis-ai/pip_list.txt`에 저장
- [x] `enable_soc_mode.sh` 실행 → `10.20.40.20` 설정, Wazuh(`10.20.40.10`) SSH 접속 성공. `alerts.json` 수집 완료 (2026-12-04, 6,075건, 파싱 실패 0)
- [ ] 이후 단계(대시보드, 관제망 격리 모드 운영) 결과
