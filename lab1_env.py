"""Read non-secret lab settings from lab1.env beside these scripts.

Used by graph_auth.py and scripts 01-05. Values in lab1.env take precedence
over exported shell variables, matching 06 and 07. The file is parsed as
KEY=value lines; it is never executed.
"""
import os
from functools import lru_cache
from pathlib import Path


ENV_FILE = Path(__file__).resolve().with_name("lab1.env")


@lru_cache(maxsize=1)
def read_env_file():

    values = {}

    if not ENV_FILE.is_file():
        return values

    for number, raw in enumerate(
        ENV_FILE.read_text(encoding="utf-8-sig").splitlines(), 1
    ):
        line = raw.strip()

        if not line or line.startswith("#"):
            continue

        if line.startswith("export "):
            line = line[7:].strip()

        if "=" not in line:
            raise RuntimeError(f"Invalid lab1.env line {number}")

        key, value = (part.strip() for part in line.split("=", 1))

        if len(value) >= 2 and value[0] == value[-1] and value[0] in ('"', "'"):
            value = value[1:-1]

        values[key] = value

    return values


def setting(name):

    value = (read_env_file().get(name) or os.environ.get(name, "")).strip()

    if not value:
        raise RuntimeError(
            f"{name} is not set. Add it to lab1.env (see lab1.env.example)."
        )

    return value


def domains():

    return [
        domain.strip()
        for domain in setting("LAB1_DOMAINS").split(",")
        if domain.strip()
    ]


def test_user():
    """Return (user name, domain, UPN) for the scripts 03-05 test user."""

    name = setting("LAB1_TEST_USER_NAME")
    domain = setting("LAB1_TEST_USER_DOMAIN")

    if domain.lower() not in (d.lower() for d in domains()):
        raise RuntimeError(
            f"LAB1_TEST_USER_DOMAIN {domain!r} is not listed in LAB1_DOMAINS."
        )

    return name, domain, f"{name}@{domain}"
