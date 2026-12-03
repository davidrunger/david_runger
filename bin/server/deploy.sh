#!/usr/bin/env bash

set -euo pipefail # exit on any error, don't allow undefined variables, pipes don't swallow errors
set -x # print commands

if [ ! -v LOCAL_TEST ] && [ "$(git config user.email)" != '' ] ; then
  echo 'You probably want to run this with LOCAL_TEST=1 ?'
  exit 1
fi

if [[ -n $(git status --porcelain) ]] ; then
  echo 'The working directory is not clean. Aborting.'
  exit 1
fi

# Check out the GIT_REV target commit (unless testing locally).
if [ ! -v LOCAL_TEST ] ; then
  git fetch
  git checkout "$GIT_REV"

  current_commit=$(git rev-parse HEAD)

  # Confirm that we were able to check out the intended commit.
  if [ "$current_commit" != "$GIT_REV" ] ; then
    echo "Failed to check out $GIT_REV; at $current_commit instead."
    exit 1
  fi
fi

# Run the install script (unless testing locally).
if [ ! -v LOCAL_TEST ] ; then
  bin/server/install.sh
fi

# Rebuild the app (for development if testing locally, otherwise for production).
if [ -v LOCAL_TEST ] ; then
  RAILS_ENV=development bin/build-docker
else
  RAILS_ENV=production bin/build-docker
fi

# Run release tasks.
bin/server/run-release-tasks

# If NGINX is not already running, then start it.
if ! nginx_container_ids=$(docker compose ps -q nginx) || [[ -z "$nginx_container_ids" ]]; then
  docker compose up --detach --remove-orphans nginx
fi

# Copy fully built out public/ directory from web to nginx via app-public volume.
# This trusted, one-off container needs root access to the Docker-managed volume. The
# long-running web and worker containers continue to use the image's unprivileged user.
docker run --rm \
  --user 0:0 \
  --mount source=david_runger_app-public,target=/app-public \
  --entrypoint cp david_runger-app -r /app/public/. /app-public/

# Perform zero downtime, rolling deploy of web/nginx.
bin/server/roll-out-web.sh

# Launch fresh versions of all other services.
docker compose up --detach --remove-orphans

# Check out and update main branch (unless testing locally).
if [ ! -v LOCAL_TEST ] ; then
  git checkout main
  git reset --hard origin/main
fi

# Verify that all expected services are running.
bin/server/verify-expected-services.sh
