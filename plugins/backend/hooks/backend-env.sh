#!/usr/bin/env bash
# Shared backend stack detection.
is_python() { [ -f pyproject.toml ] || [ -f setup.py ] || gate_has_glob "requirements*.txt"; }
is_go()     { [ -f go.mod ]; }
is_node()   { [ -f package.json ] && ! grep -qs '"next"' package.json; }
is_gradle() { [ -x ./gradlew ]; }
is_maven()  { [ -f pom.xml ]; }
is_rust()   { [ -f Cargo.toml ]; }
is_backend_project() { is_python || is_go || is_node || is_gradle || is_maven || is_rust || [ -f Makefile ]; }

# Python runner prefix: uv / poetry / .venv / plain
py_run() {
  if [ -f uv.lock ] && command -v uv >/dev/null 2>&1; then echo "uv run"
  elif [ -f poetry.lock ] && command -v poetry >/dev/null 2>&1; then echo "poetry run"
  elif [ -x .venv/bin/python ]; then echo "env PATH=$PWD/.venv/bin:$PATH"
  else echo ""; fi
}
py_has() { local r; r="$(py_run)"; $r sh -c "command -v $1" >/dev/null 2>&1; }

has_sqlc()  { gate_has_glob sqlc.yaml sqlc.yml sqlc.json; }
