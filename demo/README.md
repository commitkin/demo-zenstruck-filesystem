# Replacing a file with Doctrine ORM and Zenstruck Filesystem

[Commitkin](https://www.commitkin.com) replays [Doctrine ORM #12753](https://github.com/doctrine/orm/pull/12753) in a [dedicated demo PR](https://github.com/commitkin/demo-doctrine-orm/pull/1). The change merged on November 5, 2026. ORM began comparing objects by their database values to skip unnecessary writes. That comparison ran before Zenstruck could prepare file updates in `preUpdate`.

The first commit to introduce `isSameConvertedDatabaseValue` in the ancestry of 3.8.0 was 13ed8ade6b4e. It changed the calls in both change computation and recomputation. Of the two files changed in the distribution exports, only `src/UnitOfWork.php` affects the runtime. The other is `UPGRADE.md`. We tested both adjacent commits separately from the [published ZIPs](evidence/releases.log). The latter show the same failure after the November 14 release.

| Role | Demo revision | Original |
| --- | --- | --- |
| Parent | 045fb6d323603078b962b0a8d2e567ba1b994035 | [e635772d60ec](https://github.com/doctrine/orm/commit/e635772d60ec78fca239476d529f93464d629f10) |
| Head | dfdf6191cefaf92c635b8e51fe1df1e669ba2f27 | [13ed8ade6b4e](https://github.com/doctrine/orm/commit/13ed8ade6b4ed4b3ffddd984e910b4ab8e4beee5) |
| Proposed merge | 2b1fec4705aebeabc52763ef092f3abb878dff31 | Same tree as the head |
| Consumer | 25469b31d96aff505085f876d06454d6325a14e4 | [c77460c0](https://github.com/zenstruck/filesystem/tree/c77460c0d081f16a952c0235040426419d883644) |
| Control | [fix.patch](fix.patch) | Only the six source files from [Zenstruck #129](https://github.com/zenstruck/filesystem/pull/129), merged November 18 as [9e80bb7](https://github.com/zenstruck/filesystem/commit/9e80bb7b6f2caa5ed777e04129843631ebc004e4) |

## Test and reconstruction

The November 16 [PHP 8.4, Symfony 7.4 highest job](https://github.com/zenstruck/filesystem/actions/runs/43801172040/job/133081532963) and [coverage job](https://github.com/zenstruck/filesystem/actions/runs/43801172040/job/133081532622) failed in Zenstruck's own CI. This replay selects one [metadata data set](https://github.com/zenstruck/filesystem/blob/c77460c0d081f16a952c0235040426419d883644/tests/Filesystem/Doctrine/EventListener/NodeLifecycleListenerTestCase.php#L74-L101) from the former job. The test writes a file and an image, flushes, reloads the entity from SQLite, replaces the file and checks the contents of the test directory after another flush. The failing flush reaches the original LazyFile at UnitOfWork.php:1179 and Zenstruck's JSON type rejects it.

```
vendor/bin/phpunit --filter files_deleted_on_change@metadata tests/Filesystem/Doctrine/EventListener/Entity1NodeLifecycleListenerTest.php
```

All attempts use Zenstruck's original `src` and `tests` trees except the control, which changes only `src`. The test tree has Git ID `e48a0e193c0315103047893e13e60a314269ff03` throughout. The control moves file preparation to preFlush and retains hydrated metadata for conversion. Its source tree `8b4e83363c57fa114c9583d438dd7ac822a16eb6` matches the fix commit. We omitted the upstream workflow and removed the export exclusions so the archive contains the tests. We added the demo setup, workflow and reconstructed lock. No other test or full suite ran.

Zenstruck ignores composer.lock. [pins](pins) contains the 126 versions from the original Composer output. To recreate the historical lock in an isolated test container, we used the following command with the original manifest. We allowed those historical versions for this disposable reconstruction because some have since received advisories. Do not use this lock for deployment.

```
composer update --no-blocking --no-install --no-plugins --no-scripts --no-audit --no-progress $(sed 's/orm:3.8.0/orm:3.7.7/' demo/pins)
```

## Reproduce

Run `bash demo/replay.sh` from the evidence branch with Docker for Linux amd64, Git, curl, jq and shasum. The image pins PHP 8.4.27, Imagick 3.8.1 and Composer 2.11.3. The original job used Composer 2.11.2. The lock retains DBAL 4.6.0, FrameworkBundle 7.4.23 and PHPUnit 9.6.39. The PHP adapter checks every installed producer file against its ZIP, observes a producer file loaded by PHPUnit and fingerprints all 125 other packages. The source builds both inherit the locked 3.7.7 label because the library uses Git tags for versioning. Normalized timestamps make ZIPs reproducible.

The [production comparison](evidence/commitkin.log) records the test output from [the consumer workflow](https://github.com/commitkin/demo-zenstruck-filesystem/actions/runs/49188441831). The [local control](evidence/candidate-with-fix.log) uses the same candidate ZIP SHA-256 and dependency fingerprint. Every source attempt runs in a fresh offline Linux x86-64 container with its own SQLite file and local storage. The [additional release comparison](evidence/releases.log) installs the registry distributions with Composer and checks all other lock entries.
