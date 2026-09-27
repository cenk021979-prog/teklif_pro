import sqlite3

from alembic import command
from alembic.config import Config

from app.config import get_settings


def test_feature_migrations_upgrade_and_downgrade_preserve_existing_catalog(tmp_path, monkeypatch):
    database = tmp_path / 'features.sqlite3'
    monkeypatch.setenv('DATABASE_URL', f'sqlite+aiosqlite:///{database.as_posix()}')
    get_settings.cache_clear()
    try:
        config = Config('alembic.ini')
        command.upgrade(config, '0006_customers')
        with sqlite3.connect(database) as db:
            db.execute("INSERT INTO customers(company_name) VALUES ('Korunan müşteri')")
            db.execute("INSERT INTO products(name,sku) VALUES ('Korunan ürün','KEEP-1')")
            db.execute("INSERT INTO quotes(id,quote_code_base,quote_code,customer_id,title,total_amount_usd,exchange_rate,status) VALUES (1,'KEEP','KEEP-R0',1,'Geçmiş teklif',98.7654,40,'sent')")
            db.execute("INSERT INTO quote_items(quote_id,description,unit_price_usd,total_price_usd) VALUES (1,'Geçmiş satır',12.3456,98.7654)")
            db.commit()
        command.upgrade(config, 'head')
        with sqlite3.connect(database) as db:
            tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            assert {'projects', 'project_quotes', 'quote_templates', 'accounting_approvals',
                    'account_movements', 'incoming_invoices'} <= tables
            assert {'discount_rate', 'list_price_usd', 'price_currency', 'source_list_price', 'source_unit_price', 'source_total_price'} <= {r[1] for r in db.execute('PRAGMA table_info(quote_items)')}
            assert {'eur_exchange_rate', 'eur_exchange_rate_date', 'eur_exchange_rate_source'} <= {r[1] for r in db.execute('PRAGMA table_info(quotes)')}
            assert 'charge_type' in {r[1] for r in db.execute('PRAGMA table_info(service_visits)')}
            assert db.execute('PRAGMA integrity_check').fetchone() == ('ok',)
            assert db.execute('SELECT unit_price_usd,total_price_usd,price_currency,source_unit_price FROM quote_items').fetchone() == (12.3456, 98.7654, 'USD', None)
            assert db.execute('SELECT total_amount_usd,exchange_rate,eur_exchange_rate,status FROM quotes').fetchone() == (98.7654, 40, None, 'sent')
        command.downgrade(config, '0006_customers')
        with sqlite3.connect(database) as db:
            assert db.execute('SELECT company_name FROM customers').fetchone() == ('Korunan müşteri',)
            assert db.execute('SELECT name,sku FROM products').fetchone() == ('Korunan ürün', 'KEEP-1')
            assert db.execute('SELECT total_amount_usd,exchange_rate,status FROM quotes').fetchone() == (98.7654, 40, 'sent')
    finally:
        get_settings.cache_clear()
