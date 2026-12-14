#!/usr/bin/env bash
set -euo pipefail
for version in 3.7.7 3.8.0; do
  docker run --rm --platform linux/amd64 -v "$PWD/cache:/opt/commitkin/composer-cache" \
    -v "$PWD/original.tar:/inputs/source.tar:ro" -e COMPOSER_CACHE_DIR=/opt/commitkin/composer-cache \
    -e COMPOSER_ALLOW_SUPERUSER=1 -e version="$version" -e CI=true "$image" sh -ec '
      mkdir /work && cd /work
      tar xf /inputs/source.tar --strip-components=1
      cp composer.lock /tmp/initial.lock
      if [ "$version" = 3.8.0 ]; then
        composer --no-plugins --no-scripts update doctrine/orm:3.8.0 --no-audit --no-install --no-progress
      fi
      composer --no-plugins --no-scripts install --prefer-dist --no-progress --quiet
      php -r '\''
        function locked($file) {
          $lock = json_decode(file_get_contents($file), true, flags: JSON_THROW_ON_ERROR);
          return array_column(array_merge($lock["packages"], $lock["packages-dev"]), null, "name");
        }
        $initial = locked("/tmp/initial.lock");
        $current = locked("composer.lock");
        $target = "doctrine/orm";
        require "vendor/autoload.php";
        $unitOfWork = new ReflectionClass(Doctrine\ORM\UnitOfWork::class);
        $version = Composer\InstalledVersions::getPrettyVersion($target);
        $ref = Composer\InstalledVersions::getReference($target);
        if ($version !== getenv("version") || $ref !== $current[$target]["dist"]["reference"] || $current[$target]["dist"]["type"] !== "zip") exit(1);
        echo "$version $ref ", $unitOfWork->getFileName(), "\n";
        unset($initial[$target], $current[$target]);
        if ($current != $initial) exit(1);
        echo count($current), " other locked packages unchanged\n";
      '\''
      sh demo/setup.sh
      code=0
      vendor/bin/phpunit --filter "files_deleted_on_change@metadata" tests/Filesystem/Doctrine/EventListener/Entity1NodeLifecycleListenerTest.php || code=$?
      if [ "$version" = 3.7.7 ]; then test "$code" = 0; else test "$code" = 2; fi
    '
done
