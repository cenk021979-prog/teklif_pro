"""Kullanıcı yetkileri (çalışma alanları) ve açılış ekranı.

Kararlar (06.10.2026, docs/checkpoints/TP_ROL_VE_ACILIS_KARARLARI_2026-10-06.md):
- Dört yetki: Satış (sales), Servis (service), Muhasebe (accounting), Yönetici (admin).
  Bir kişiye birden fazla verilebilir; Yönetici bütün modülleri kullanır.
- Yetki ≠ açılış ekranı: açılışı kişi yalnız yetkili olduğu alanlardan seçer.
- Yetkisi olmayan bölüm yalnız arayüzde gizlenmez; sunucu da reddeder (403).
"""
from __future__ import annotations

from collections.abc import Iterable

ROLES = ("sales", "service", "accounting", "admin")
ROLE_LABELS = {"sales": "Satış", "service": "Servis", "accounting": "Muhasebe", "admin": "Yönetici"}
# Açılış ekranı seçilmemiş ya da artık yetkili değilse sırayla ilk uygun olan.
HOME_PRIORITY = ("admin", "service", "sales", "accounting")

READ_METHODS = {"GET", "HEAD", "OPTIONS"}
ANY = "any"  # oturum açmış her kullanıcı

# Yol öneki → (okuma yetkileri, yazma yetkileri). Yönetici her şeye erişir.
# Listede olmayan korumalı yol yalnız Yöneticiye açıktır (kapalı varsayılan).
# Daha özel önek önce gelir.
MODULE_RULES: tuple[tuple[str, object, object], ...] = (
    ("/users/technicians", {"service"}, set()),
    ("/users", set(), set()),
    ("/system", set(), set()),
    ("/settings", ANY, set()),
    ("/customers", ANY, ANY),
    ("/exchange-rates", ANY, ANY),
    ("/products", ANY, {"sales", "accounting"}),
    ("/quotes", {"sales"}, {"sales"}),
    ("/quick-quotes", {"sales"}, {"sales"}),
    ("/quote-templates", {"sales"}, {"sales"}),
    ("/projects", {"sales"}, {"sales"}),
    ("/service-requests", {"service"}, {"service"}),
    ("/visits", {"service", "accounting"}, {"service"}),
    ("/invoices", {"accounting"}, {"accounting"}),
    ("/accounting", {"accounting"}, {"accounting"}),
    ("/documents", {"accounting"}, {"accounting"}),
)


def normalize_roles(values: Iterable[str] | None) -> list[str]:
    """Geçerli, tekrarsız, sabit sırada yetki listesi."""
    wanted = {str(v).strip().lower() for v in (values or [])}
    return [role for role in ROLES if role in wanted]


def user_roles(user) -> set[str]:
    # Yetki alanı olmayan kullanıcı nesnesi hiçbir yetki taşımaz (kapalı varsayılan).
    return set(normalize_roles(getattr(user, "roles", None)))


def is_admin(user) -> bool:
    return "admin" in user_roles(user)


def permitted_homes(user) -> list[str]:
    roles = user_roles(user)
    if "admin" in roles:
        return list(HOME_PRIORITY)
    return [home for home in HOME_PRIORITY if home in roles]


def effective_home(user) -> str | None:
    homes = permitted_homes(user)
    chosen = getattr(user, "start_screen", None)
    if chosen in homes:
        return chosen
    return homes[0] if homes else None


def _allows(rule: object, roles: set[str]) -> bool:
    if rule == ANY:
        return bool(roles)
    return bool(roles & rule)  # type: ignore[operator]


def can_access(user, path: str, method: str) -> bool:
    roles = user_roles(user)
    if "admin" in roles:
        return True
    for prefix, read_rule, write_rule in MODULE_RULES:
        if path == prefix or path.startswith(prefix + "/") or path.startswith(prefix + "?"):
            return _allows(read_rule if method.upper() in READ_METHODS else write_rule, roles)
    return False
