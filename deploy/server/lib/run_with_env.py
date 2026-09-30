"""Servisle aynı ortamda komut çalıştırır (runuser ile birlikte kullanılır).

    runuser -u teklifpro -- python3 run_with_env.py ENV_FILE WORKDIR -- KOMUT ARGÜMANLAR...

ENV_FILE KEY=VALUE satırlarından okunur (systemd EnvironmentFile gibi: boş
satır ve # yorumları atlanır, değerin başındaki/sonundaki tırnak kaldırılır).
Dosya kabukta ÇALIŞTIRILMAZ. Ortam temiz başlar: yalnız PATH, HOME, LANG ve
dosyadaki anahtarlar geçer.
"""
import os
import sys


def parse(path: str) -> dict[str, str]:
    values: dict[str, str] = {}
    with open(path, encoding="utf-8") as fh:
        for raw in fh:
            line = raw.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            key, value = line.split("=", 1)
            key = key.strip()
            if key.startswith("export "):
                key = key[len("export "):].strip()
            value = value.strip()
            if len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
                value = value[1:-1]
            values[key] = value
    return values


def main() -> None:
    if len(sys.argv) < 5 or sys.argv[3] != "--":
        sys.exit("Kullanım: run_with_env.py ENV_FILE WORKDIR -- KOMUT ...")
    env_file, workdir, command = sys.argv[1], sys.argv[2], sys.argv[4:]
    env = {
        "PATH": "/usr/local/bin:/usr/bin:/bin",
        "HOME": "/var/lib/teklifpro",
        "LANG": "C.UTF-8",
        "PYTHONIOENCODING": "utf-8",
    }
    env.update(parse(env_file))
    # Servisle aynı: oluşturulan dosyalar (DB, yedek) başkalarına kapalı.
    os.umask(0o027)
    os.chdir(workdir)
    os.execve(command[0], command, env)


if __name__ == "__main__":
    main()
