# 사내 NAS 배포 가이드

시놀로지(Synology DSM) 기준으로 작성했고, QNAP도 흐름은 동일합니다(아래 참고).

## 사전 확인

- **CPU**: x86_64 또는 ARM64 모델 모두 지원 (Mattermost·PostgreSQL 이미지가 두 아키텍처 모두 제공)
- **메모리**: 최소 2GB 여유 권장 (수십 명 규모 기준)
- **패키지**: DSM 7.2 이상이면 **Container Manager**, 이하면 **Docker** 패키지 설치

## 1. 파일 올리기

SSH를 켜고(제어판 → 터미널 및 SNMP → SSH 활성화) 접속한 뒤:

```bash
# 도커용 공유 폴더 아래에 배치 (경로는 NAS 환경에 맞게)
cd /volume1/docker
git clone https://github.com/jtkim1107-sudo/MSNLIPACO.git mattermost
cd mattermost
```

git이 없으면 File Station으로 리포지토리 파일들을 `/volume1/docker/mattermost`에 업로드해도 됩니다.

## 2. 초기화 및 설정

```bash
sudo sh setup.sh        # 데이터 폴더 생성 + 권한(UID 2000) 설정 + .env 생성
sudo vi .env            # 반드시 수정:
```

- `POSTGRES_PASSWORD` — 강한 비밀번호로 변경
- `MM_SERVICESETTINGS_SITEURL` — 직원들이 접속할 실제 주소
  - 사내망 전용이면: `http://<NAS-IP>:8065`
  - 도메인 + HTTPS(권장): `https://chat.company.co.kr` (3단계 리버스 프록시 설정 후)

## 3. 실행

```bash
sudo docker compose up -d
sudo docker compose ps            # 둘 다 healthy 인지 확인
curl http://localhost:8065/api/v4/system/ping   # {"status":"OK"} 나오면 정상
```

> Container Manager UI를 선호하면: **프로젝트 → 생성 → 경로에 `/volume1/docker/mattermost` 지정** 하면 같은 compose가 프로젝트로 등록되어 UI에서 시작/중지/로그 확인이 가능합니다. (단, `setup.sh`는 SSH에서 먼저 실행해야 합니다.)

브라우저에서 `http://<NAS-IP>:8065` 접속 → **첫 가입 계정이 시스템 관리자**가 됩니다.

## 4. HTTPS — DSM 리버스 프록시 (권장)

DSM에 내장된 리버스 프록시로 8065 포트를 감추고 HTTPS를 적용합니다.

1. **인증서**: 제어판 → 보안 → 인증서 → Let's Encrypt 인증서 발급 (도메인 필요. 사내 DNS에 `chat.company.co.kr → NAS IP` 등록)
2. **리버스 프록시 규칙**: 제어판 → 로그인 포털 → 고급 → 리버스 프록시 → 생성
   - 소스: HTTPS / `chat.company.co.kr` / 443
   - 대상: HTTP / `localhost` / 8065
3. **WebSocket 헤더 (필수!)**: 방금 만든 규칙 → 사용자 지정 헤더 → 생성 → **WebSocket** 버튼 클릭
   (자동으로 `Upgrade`/`Connection` 헤더 2개가 추가됩니다. 이걸 빠뜨리면 로그인은 되는데 실시간 메시지가 안 옵니다)
4. `.env`의 `MM_SERVICESETTINGS_SITEURL`을 `https://chat.company.co.kr`로 바꾸고 `sudo docker compose up -d` 재실행
5. 방화벽을 쓴다면 443 허용, 8065는 사내망 외부에서 차단

## 5. 백업 (Hyper Backup)

데이터가 전부 `볼륨경로/mattermost/volumes/` 아래 바인드 마운트라 NAS 백업 도구로 그대로 잡으면 됩니다.

- **파일**: Hyper Backup 작업에 `/volume1/docker/mattermost/volumes` 폴더 포함
- **DB 정합성**: 실행 중 폴더 복사만으로는 DB가 깨질 수 있으므로, 백업 전 덤프를 뜨는 예약 작업 추가
  (제어판 → 작업 스케줄러 → 사용자 정의 스크립트, 매일 새벽):

```bash
docker exec mattermost-postgres pg_dump -U mmuser mattermost | gzip \
  > /volume1/docker/mattermost/backup-$(date +%F).sql.gz
find /volume1/docker/mattermost -name 'backup-*.sql.gz' -mtime +14 -delete
```

## 6. 업그레이드

```bash
cd /volume1/docker/mattermost
sudo vi .env                    # MATTERMOST_VERSION 변경
sudo docker compose pull && sudo docker compose up -d
```

업그레이드 전 5번의 백업이 있는지 확인하세요.

## QNAP인 경우

- **Container Station** 설치 → *Applications*(응용 프로그램) 메뉴가 docker compose를 그대로 지원합니다.
- 파일은 `/share/Container/mattermost` 같은 공유 폴더에 두고, `setup.sh`는 SSH에서 실행하세요.
- 리버스 프록시는 QNAP 내장 프록시 대신 Nginx Proxy Manager 컨테이너를 쓰는 것이 WebSocket 설정이 쉽습니다 (규칙에서 "Websockets Support" 토글만 켜면 됨).

## 문제 해결

| 증상 | 원인/해결 |
|---|---|
| mattermost 컨테이너가 재시작 반복 | `sudo docker compose logs mattermost` 확인. 대부분 `volumes/app` 권한 문제 → `sudo chown -R 2000:2000 volumes/app` |
| 로그인은 되는데 메시지가 실시간으로 안 옴 | 리버스 프록시 WebSocket 헤더 누락 (4-3 참고) |
| 이미지·링크가 깨짐, 알림 링크가 이상함 | `MM_SERVICESETTINGS_SITEURL`이 실제 접속 주소와 다름 |
| 8065 포트 충돌 | `.env`의 `MATTERMOST_PORT` 변경 |
