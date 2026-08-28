#!/bin/sh
# 최초 1회 실행: 데이터 디렉터리를 만들고 Mattermost 컨테이너 유저(UID 2000)에게
# 소유권을 부여합니다. NAS에서는 sudo 로 실행하세요: sudo sh setup.sh
set -eu
cd "$(dirname "$0")"

mkdir -p \
  volumes/db/data \
  volumes/app/config \
  volumes/app/data \
  volumes/app/logs \
  volumes/app/plugins \
  volumes/app/client-plugins \
  volumes/app/bleve-indexes

chown -R 2000:2000 volumes/app

if [ ! -f .env ]; then
  cp .env.example .env
  echo ".env 파일을 생성했습니다. POSTGRES_PASSWORD 와 MM_SERVICESETTINGS_SITEURL 을 수정한 뒤:"
  echo "  docker compose up -d"
else
  echo "완료. docker compose up -d 로 실행하세요."
fi
