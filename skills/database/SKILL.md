---
name: database
category: Database
description: "Use when writing or editing database code on Postgres: SQLAlchemy models, Drizzle schema files, Alembic or drizzle-kit migrations, indexes, constraints, queries that load related rows, seeds, the test database. Holds this team's house style for tables and migrations. Not a SQL or ORM tutorial."
metadata:
  gate-paths: "**/models/**/*.py, **/models.py, **/alembic/**/*.py, **/migrations/**/*.py, **/schema/**/*.ts, **/drizzle.config.ts, **/drizzle/**/*.sql, **/*.sql"
---

# Database

How this team shapes tables and changes them. SQL and the ORMs you already know; this is the house style.
Transactions, pagination and "the service commits" are in backend. Folder layout is in code-structure.
Squawk lints every migration (lock timeout, concurrent indexes, `NOT VALID`, drops, type changes). Fix what it reports; do not silence it.

## Stack

| Job | Python | Node | Never |
|-----|--------|------|-------|
| Database | Postgres | Postgres | SQLite, even in tests |
| Models | SQLAlchemy 2 `Mapped[...]`, one `Base` with a naming convention | Drizzle `pgTable`, one file per domain in `db/schema/` | a hand-written type beside the table |
| Column names | snake_case attributes | camelCase keys + `casing: "snake_case"` in `drizzle()` **and** `drizzle.config.ts` | names typed by hand: `text("first_name")` |
| Primary key | `BigInteger, Identity(always=True)` | `bigint({ mode: "number" }).primaryKey().generatedAlwaysAsIdentity()` | `serial`, a random uuid v4 |
| Time | `DateTime(timezone=True)` set once on `Base.type_annotation_map` | `timestamp({ withTimezone: true })` | a timestamp with no zone |
| Money | one shared `MONEY = Numeric(12, 2)`, `Decimal` | `numeric({ precision: 12, scale: 2 })`, read as a string | `float`, `real`, `mode: "number"` |
| Fixed choices | `String` + `CheckConstraint`, values from one `Literal` | `text({ enum })` + `check()`, values from one `as const` list | a Postgres enum type |
| Migrations | Alembic autogenerate, then read and edit | `drizzle-kit generate --name=...`, then read | `drizzle-kit push`, `create_all`, editing an applied file |

## Tables

- **Names:** tables plural snake_case (`booking_items`), a foreign key is `<thing>_id`, an instant ends in `_at`, a calendar day ends in `_on` or is a plain noun and is a `DATE`.
- **Every table has `created_at`; a table whose rows change has `updated_at`.** Both `NOT NULL` with a database default of `now()`. The ORM's "on update" hook does not run for raw SQL, so a raw `UPDATE` sets `updated_at` itself.
- **`NOT NULL` unless empty means something.** `NULL` is "not known" or "does not apply". Never keep both `NULL` and `''` for the same idea.
- **A default lives in the database** (`server_default`, `.default()`), not only in Python or TypeScript, so a row written by a migration or by hand gets it too.
- **The database refuses bad rows.** A range, a pair of columns that go together, an allowed value: each is a named `CHECK`, not only a schema rule in the API.

```python
# BAD: a Postgres enum (removing a value means drop and recreate the type), a float, a naive time
status: Mapped[Status] = mapped_column(Enum(Status))
total: Mapped[float]
paid_at: Mapped[datetime] = mapped_column(DateTime)

# GOOD
Status = Literal["pending", "paid", "cancelled"]
STATUSES: tuple[str, ...] = get_args(Status)

class Order(Base, TimestampMixin):
    __tablename__ = "orders"
    __table_args__ = (
        CheckConstraint(f"status IN {STATUSES!r}", name="status_allowed"),
        CheckConstraint("total >= 0", name="total_not_negative"),
        Index("ix_orders_user_id_created_at", "user_id", "created_at"),
    )
    id: Mapped[int] = mapped_column(BigInteger, Identity(always=True), primary_key=True)
    user_id: Mapped[int] = mapped_column(BigInteger, ForeignKey("users.id", ondelete="RESTRICT"))
    status: Mapped[str] = mapped_column(String(20), server_default="pending")
    total: Mapped[Decimal] = mapped_column(MONEY)
    paid_at: Mapped[datetime | None]
```

## Foreign keys and deletes

Every foreign key says what happens on delete. Choose by what the child row is:

- **A part that cannot exist alone** (an order line, a session, a join row): `CASCADE`.
- **A record with history or money** (an order, a payment, an invoice): `RESTRICT`. Deleting the parent must fail loudly.
- **History that must outlive its author** (an audit row, a "created by"): nullable + `SET NULL`.

A foreign key column has the same type as the key it points at. A `bigint` key with an `integer` column pointing at it works until the numbers get big.

**Delete rows for real by default.** Keep a row only when other rows still need its name (a removed user, an archived category). Then it is one nullable `deleted_at` or `archived_at` instant, never a boolean plus a date. Every query on that table filters it, and a unique rule on it becomes a partial index.

```ts
// BAD: a removed org still blocks its slug, and two fields can disagree
archived: boolean().notNull().default(false),
archivedAt: timestamp({ withTimezone: true }),
(t) => [unique().on(t.slug)]

// GOOD
deletedAt: timestamp({ withTimezone: true }),
(t) => [uniqueIndex().on(t.slug).where(sql`${t.deletedAt} is null`)]
```

**Audit:** one generic `audit_log` table (who, action, table, row id, before, after as JSONB), written by the service inside the same transaction as the change. Not a trigger, not a history table per entity.

## Indexes

- **Every foreign key column is indexed**, alone or as the first column of a composite. Postgres does not do it for you. Say so in a comment when a composite is doing that job.
- **Composite order:** the columns compared with `=` first, then the range or sort column.
- **"Only one per owner"** (one default account per user) is a partial unique index: `UNIQUE (user_id) WHERE is_default`.
- **Case-insensitive uniqueness** is a unique index on `lower(name)`, and the query compares `lower(name)` too.
- **An index exists because a query uses it.** No speculative indexes.

## Loading related rows

Never run a query inside a loop. Load the list, collect the ids, load the children in one query.

```python
# BAD: one query per order; under async it raises instead of loading
for order in orders:
    order.lines

# GOOD: relationships are lazy="raise", and each query says what it loads
lines: Mapped[list["OrderLine"]] = relationship(lazy="raise")

select(Order).options(selectinload(Order.lines), joinedload(Order.customer))
```

- **Python:** every `relationship()` is `lazy="raise"`. `selectinload` for a list of children, `joinedload` for a single parent. Never `joinedload` a list on a paged query: the limit counts joined rows.
- **Node:** `db.query` with `with:` and named `columns` for nested shapes; `db.select()` with joins for flat rows and totals.
- **Raw SQL** is for reports and statements the query builder makes unreadable. Always bound parameters, never string-built values, and the owner filter still applies.

## Migrations

Generate, then read every line before it runs. The generator sees a rename as "drop and add", which loses the data.

- **One change per migration**, named for what changed: `0031_add_order_paid_at`. Never edit a migration that has run anywhere but your machine; write a new one.
- **Schema and data never share a migration.** Tables, columns and indexes in one; `UPDATE`, `INSERT` and `DELETE` in the next.
- **A data migration is plain SQL**, never the app's models (they will not match this schema in a year). It is safe to run twice, and it works in batches on a big table.
- **Alembic: `downgrade` really undoes the change.** When it cannot (dropped data, a one-way backfill), it says why in one line, never a bare `pass`. Drizzle has no down: fix a mistake with a new migration.
- **Migrations run as one step before the app starts**, not from request code. Where several copies boot together, take an advisory lock.

### Changing a table that is in use

The old code is still running while the migration runs, so every step must work with both versions. A brand-new table needs none of this.

```sql
-- BAD: one deploy; the running code still reads "name" and the new column has no values
ALTER TABLE users RENAME COLUMN name TO full_name;
ALTER TABLE users ADD COLUMN locale text NOT NULL;

-- GOOD: add, fill, then tighten, each its own migration
ALTER TABLE users ADD COLUMN locale text;                 -- 1. nullable (or a constant default)
UPDATE users SET locale = 'es' WHERE locale IS NULL;      -- 2. backfill, its own migration
ALTER TABLE users ALTER COLUMN locale SET NOT NULL;       -- 3. tighten
```

- **Rename = add the new column, write both, copy, switch reads, drop the old one.** Never rename in place.
- **Drop a column or table one release after the code stopped using it.**
- **A new constraint on a table with rows** is checked against the rows first: write the query that finds the offenders, and fix them in a data migration before it.

## Seeds and the test database

- **Rows the app cannot run without** (lookup values, the first legal text) are a data migration, safe to run twice.
- **Demo and sample rows** are a seed script that refuses to run in production.
- **Tests use a real Postgres**, a separate database whose name ends in `_test`, built by running the migrations to head. The setup refuses any other name. Each test runs in a transaction that is rolled back.

## Connections

One engine or pool per process, built at start: `pool_pre_ping=True` and `expire_on_commit=False` in Python, one `pg` `Pool` with a `max` in Node. One session per request, from a dependency. In Node a helper that writes takes the `tx` as an argument, and nothing inside a transaction callback uses `db`.

## Rules

1. **Always use a `bigint` identity key** — never `serial`; a uuid only when the id is made outside the database.
2. **Always store instants as `timestamptz`** and calendar days as `DATE`.
3. **Always give tables `created_at`**, and `updated_at` when rows change — a raw `UPDATE` sets it itself.
4. **Always store money as `NUMERIC` with its currency in the column beside it** — never a float or a JS number; a string on the wire.
5. **Never create a Postgres enum type** — text plus a named `CHECK`, values from one list in code.
6. **Always make a column `NOT NULL` unless empty has a meaning**, and put defaults in the database.
7. **Always let the tool name things**: the naming convention in Python, `casing: "snake_case"` in both Drizzle places.
8. **Always state `ON DELETE`**: `CASCADE` for parts, `RESTRICT` for records, `SET NULL` for history.
9. **Always match a foreign key's type to the key it points at**, and index it.
10. **Never soft-delete by default** — when a row must stay, one nullable instant and partial unique indexes.
11. **Always write audit rows in the same transaction as the change**, from the service.
12. **Never query in a loop** — `lazy="raise"` on every relationship, and say what each query loads.
13. **Always read a generated migration before it runs** — a rename shows up as drop and add.
14. **Never mix schema and data in one migration**, and never use app models in a data migration.
15. **Never edit an applied migration** and never `push` to a shared database.
16. **Always write a real `downgrade` in Alembic**, or one line saying why there is none.
17. **Always change a live table in steps the old code survives**: add, backfill, tighten; drop a release later.
18. **Always test against a migrated Postgres `_test` database** — never SQLite, never `create_all`.
