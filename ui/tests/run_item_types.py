#!/usr/bin/env python3
"""Run pure QML contracts against the module produced by `just check`.

The CXX-Qt plugin is linked into the application and cannot be loaded by the
test runner (native-tests/qml_test_runner.cpp). The Rust bridge is verified
separately by application checks.
"""

import os
import shutil
import subprocess
import sys
from pathlib import Path
from tempfile import TemporaryDirectory


ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "packaging"))
from metadata import cargo_target_directory

MODULE_PATH = Path("org/kryptopass/desktop")


def prepare_module(destination: Path) -> None:
    generated_module = cargo_target_directory() / "cxxqt/qml_modules" / MODULE_PATH
    qmldir = generated_module / "qmldir"
    if not qmldir.is_file():
        raise FileNotFoundError(f"Missing {qmldir}; run `just check` first")

    for source in sorted(generated_module.rglob("*.qml")):
        target = destination / source.relative_to(generated_module)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)

    lines = []
    for line in qmldir.read_text(encoding="utf-8").splitlines(keepends=True):
        tokens = line.split()
        if tokens[:2] == ["optional", "plugin"]:
            continue
        if tokens[:1] == ["classname"]:
            continue
        if (
            tokens[:1] == ["prefer"]
            and len(tokens) >= 2
            and tokens[1].startswith((":/", "qrc:/"))
        ):
            continue
        lines.append(line)
    # Stand-ins for the types that live in Rust.
    for fixture in sorted((Path(__file__).resolve().parent / "fixtures").glob("*.qml")):
        shutil.copy2(fixture, destination / fixture.name)
        if not any(line.split()[:1] == [fixture.stem] for line in lines):
            lines.append(f"{fixture.stem} 1.0 {fixture.name}\n")
    (destination / "qmldir").write_text("".join(lines), encoding="utf-8")


def main() -> int:
    try:
        runner = cargo_target_directory() / "qml-test-runner" / "qml_test_runner"
        if not runner.is_file():
            raise FileNotFoundError(f"Missing {runner}; run `just test-items`")
        environment = os.environ.copy()
        environment.update(
            QT_QPA_PLATFORM="offscreen",
            QT_QUICK_CONTROLS_STYLE="org.kde.desktop",
            QT_FORCE_STDERR_LOGGING="1",
            LANG="C.UTF-8",
            LC_ALL="C.UTF-8",
        )
        with TemporaryDirectory(prefix="kryptopass-qml-tests-") as temporary:
            modules = Path(temporary)
            prepare_module(modules / MODULE_PATH)
            return subprocess.run(
                [
                    str(runner),
                    "-import",
                    str(modules),
                    "-input",
                    str(Path(__file__).resolve().parent),
                    *sys.argv[1:],
                ],
                cwd=ROOT,
                env=environment,
                check=False,
            ).returncode
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"QML contract runner: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
