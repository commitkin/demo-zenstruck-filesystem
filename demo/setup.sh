#!/bin/sh
set -eu
php -r 'echo PHP_VERSION, " ", PHP_OS, " ", php_uname("m"), "\n";'
composer --no-plugins --version
sha256sum tests/Filesystem/Doctrine/EventListener/Entity1NodeLifecycleListenerTest.php tests/Filesystem/Doctrine/EventListener/NodeLifecycleListenerTestCase.php tests/Fixtures/files/metadata.jpg src/Filesystem/Doctrine/Types/JsonType.php vendor/doctrine/orm/src/UnitOfWork.php
