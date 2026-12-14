#!/usr/bin/env bash
# From the evidence branch, run bash demo/replay.sh with Docker, git, curl and jq.
set -euo pipefail
app=25469b31d96aff505085f876d06454d6325a14e4
parent=045fb6d323603078b962b0a8d2e567ba1b994035
candidate=dfdf6191cefaf92c635b8e51fe1df1e669ba2f27
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
git archive --prefix=app/ "$app" > "$work/original.tar"
export GIT_INDEX_FILE="$work/index"
git read-tree "$app"
git apply --cached demo/fix.patch
git archive --prefix=app/ "$(git write-tree)" > "$work/fixed.tar"
unset GIT_INDEX_FILE
docker build --platform linux/amd64 --iidfile "$work/image" - < demo/Dockerfile
image=$(cat "$work/image")
cp demo/releases.sh "$work/"
cd "$work"
mkdir cache
curl -fsSL https://raw.githubusercontent.com/commitkin/commitkin/aadb2aca30a8f03e8092a4a5f91a51c7ddbc1cb8/runner/assets/composer_suite.php -o suite.php
echo "199d290721be606e32f9fd6467afecd6b98f6b37dd1bec6552d0ee5083a48a64  suite.php" | shasum -a 256 -c -
curl -fsSL https://codeload.github.com/commitkin/demo-doctrine-orm/tar.gz/$parent -o base.tar
curl -fsSL https://codeload.github.com/commitkin/demo-doctrine-orm/tar.gz/$candidate -o head.tar
common=(docker run --platform linux/amd64 --rm --cap-drop ALL --security-opt=no-new-privileges --pids-limit 512 --memory 4g -v "$PWD/suite.php:/composer_suite.php:ro" --entrypoint php)
"${common[@]}" -v "$PWD/cache:/opt/commitkin/composer-cache" -v "$PWD/original.tar:/inputs/source.tar:ro" "$image" /composer_suite.php prepare composer.lock
for rev in base head; do
  mkdir -p "dist-$rev"
  "${common[@]}" --network none -v "$PWD/$rev.tar:/inputs/source.tar:ro" -v "$PWD/dist-$rev:/output" \
    -e 'COMMITKIN_BUILD_SETUP=find . -exec touch -t 202611160000 {} +' "$image" /composer_suite.php build composer.json doctrine/orm
done
attempt() {
  echo "Doctrine ORM $1 / Zenstruck Filesystem $2"
  status=0
  "${common[@]}" --network none -v "$PWD/cache:/opt/commitkin/composer-cache" -v "$PWD/dist-$1/change.zip:/inputs/change.zip:ro" \
    -v "$PWD/$2.tar:/inputs/source.tar:ro" -e CI=true -e 'COMMITKIN_SETUP=sh demo/setup.sh' \
    -e 'COMMITKIN_COMMAND=["vendor/bin/phpunit","--filter","files_deleted_on_change@metadata","tests/Filesystem/Doctrine/EventListener/Entity1NodeLifecycleListenerTest.php"]' \
    "$image" /composer_suite.php test composer.lock doctrine/orm 2>&1 | tee "$4.log" || status=$?
  test "$status" = "$3"
  if [ "$status" = 1 ]; then
    grep -Fq 'Doctrine\DBAL\Types\Exception\InvalidType: Could not convert PHP value of type Zenstruck\Filesystem\Node\File\LazyFile' "$4.log"
    grep -Fq 'Entity1NodeLifecycleListenerTest::files_deleted_on_change with data set "metadata"' "$4.log"
    grep -Fq 'NodeLifecycleListenerTestCase.php:95' "$4.log"
  else
    grep -Fq 'OK (1 test, 9 assertions)' "$4.log"
  fi
}
attempt base original 0 parent
attempt head original 1 candidate
attempt head original 1 retry
attempt head fixed 0 control
test "$(grep -h '^COMMITKIN_PACKAGE ' candidate.log retry.log control.log | sort -u | wc -l)" -eq 1
test "$(grep -h '^COMMITKIN_PACKAGE ' parent.log candidate.log | cut -d' ' -f2- | jq -r .dependencies | sort -u | wc -l)" -eq 1
image="$image" bash releases.sh
