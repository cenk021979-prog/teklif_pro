"""Teklif Pro kullanıcı yönetimi (sunucu handoff).

Sunucuda kayıt ucu yoktur; ilk kullanıcı bu araçla açılır.

    python tools/create_user.py create --username cenk --email cenk@firma.com \
        --full-name "Cenk" --company "Güde Teknoloji"
    python tools/create_user.py set-password --username cenk
    python tools/create_user.py set-roles --username ahmet --roles service,sales
    python tools/create_user.py list

Yetkiler: sales (Satış), service (Servis), accounting (Muhasebe), admin (Yönetici).
`create` için --roles verilmezse kişi Yönetici olur (bugünkü davranış).

Şifre komut satırında verilmez: ekranda görünmeyen istemle sorulur (ya da
otomasyon için TEKLIFPRO_NEW_PASSWORD ortam değişkeninden okunur). Şifre
hiçbir yere yazdırılmaz ve kaydedilmez; veritabanında yalnız PBKDF2 özeti durur.
"""
from __future__ import annotations

import argparse
import asyncio
import getpass
import os
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1]
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from sqlalchemy import or_, select  # noqa: E402

from app.core.security import hash_password  # noqa: E402
from app.database import create_engine, create_session_factory  # noqa: E402
from app.config import get_settings  # noqa: E402
from app.core.roles import normalize_roles, ROLES  # noqa: E402
from app.models.user import User  # noqa: E402

MIN_INITIAL_PASSWORD_LENGTH = 4
MIN_PASSWORD_LENGTH = 10


def parse_roles(text: str) -> list[str]:
    raw = [part.strip().lower() for part in text.split(",") if part.strip()]
    unknown = sorted(set(raw) - set(ROLES))
    if unknown:
        raise SystemExit("Bilinmeyen yetki: " + ", ".join(unknown) + " (geçerli: " + ", ".join(ROLES) + ")")
    roles = normalize_roles(raw)
    if not roles:
        raise SystemExit("En az bir yetki verin.")
    return roles


def read_password(min_length: int = MIN_PASSWORD_LENGTH) -> str:
    env = os.environ.get("TEKLIFPRO_NEW_PASSWORD")
    if env:
        password = env
    else:
        password = getpass.getpass("Yeni şifre: ")
        if password != getpass.getpass("Yeni şifre (tekrar): "):
            raise SystemExit("Şifreler uyuşmuyor.")
    if len(password) < min_length:
        raise SystemExit(f"Şifre en az {min_length} karakter olmalı.")
    return password


async def run(args, database_url: str) -> int:
    engine = create_engine(database_url)
    sessions = create_session_factory(engine)
    try:
        async with sessions() as session:
            if args.cmd == "list":
                users = (await session.scalars(select(User).order_by(User.id))).all()
                for u in users:
                    state = "aktif" if u.is_active else "pasif"
                    roles = ",".join(normalize_roles(u.roles)) or "-"
                    print(f"{u.id:>3}  {u.username:<20} {u.email:<32} {state:<6} {roles}")
                if not users:
                    print("Kullanıcı yok. İlk kullanıcı için: create")
                return 0
            if args.cmd == "create":
                exists = await session.scalar(
                    select(User).where(or_(User.username == args.username, User.email == args.email))
                )
                if exists:
                    raise SystemExit("Bu kullanıcı adı ya da e-posta zaten var. Şifre için: set-password")
                user = User(
                    username=args.username,
                    email=args.email,
                    password_hash=hash_password(read_password(min_length=MIN_INITIAL_PASSWORD_LENGTH)),
                    full_name=args.full_name,
                    company_name=args.company,
                    is_active=True,
                    roles=parse_roles(args.roles),
                )
                session.add(user)
                await session.commit()
                print(f"Kullanıcı oluşturuldu: {user.username} (id {user.id})")
                return 0
            user = await session.scalar(select(User).where(User.username == args.username))
            if user is None:
                raise SystemExit("Kullanıcı bulunamadı.")
            if args.cmd == "set-password":
                user.password_hash = hash_password(read_password())
                user.is_active = True
                await session.commit()
                print(f"Şifre güncellendi: {user.username}")
            elif args.cmd == "set-roles":
                user.roles = parse_roles(args.roles)
                await session.commit()
                print(f"Yetkiler güncellendi: {user.username} → {','.join(user.roles)}")
            elif args.cmd == "deactivate":
                user.is_active = False
                await session.commit()
                print(f"Kullanıcı pasifleştirildi: {user.username}")
            return 0
    finally:
        await engine.dispose()


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description="Teklif Pro kullanıcı yönetimi")
    sub = parser.add_subparsers(dest="cmd", required=True)
    create = sub.add_parser("create")
    create.add_argument("--username", required=True)
    create.add_argument("--email", required=True)
    create.add_argument("--full-name", required=True)
    create.add_argument("--company", default=None)
    create.add_argument("--roles", default="admin", help="virgülle: sales,service,accounting,admin")
    for name in ("set-password", "deactivate"):
        sub.add_parser(name).add_argument("--username", required=True)
    roles_cmd = sub.add_parser("set-roles")
    roles_cmd.add_argument("--username", required=True)
    roles_cmd.add_argument("--roles", required=True, help="virgülle: sales,service,accounting,admin")
    sub.add_parser("list")
    args = parser.parse_args(argv)
    database_url = get_settings().database_url
    if not database_url:
        raise SystemExit("DATABASE_URL tanımlı değil (.env ya da ortam).")
    return asyncio.run(run(args, database_url))


if __name__ == "__main__":
    raise SystemExit(main())
