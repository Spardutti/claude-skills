---
name: backend
category: Backend
description: "Use when writing or editing backend code in Python or Node: routes, services, input validation, auth and per-user scoping, error responses, transactions, config, outbound HTTP, list endpoints, scheduled work. Holds this team's stack and house style for an API. Not a FastAPI or Express tutorial."
---

# Backend

How this team builds an API. The frameworks you already know; this is the house style.
Folder layout is in code-structure. Migrations and query shape are in database.

## Stack

| Job | Python | Node | Never |
|-----|--------|------|-------|
| Framework | FastAPI, async | Express 5 (tRPC where a repo has it) | Django, Flask |
| Database | SQLAlchemy async + asyncpg | Drizzle + `pg` | a sync driver in async code |
| Migrations | Alembic | drizzle-kit | editing tables by hand |
| Input and output schemas | pydantic | zod | hand-written `if` checks |
| Config | pydantic-settings | one zod-parsed `env` module | `os.environ` / `process.env` elsewhere |
| Auth | PyJWT behind one dependency | better-auth | a hand-rolled session or hash |
| Outbound HTTP | httpx | `fetch` + `AbortSignal.timeout` | `requests`, a call with no timeout |
| Logging | `logging.getLogger(__name__)` | pino | `print`, `console.*`, logging a secret or a body |
| Tests | pytest + httpx | Vitest + supertest | |

## Layers

Two layers. A route reads the request, calls one service function, and shapes the answer.
A service holds the rules and the queries, and never touches the request or response object.
Add a repository layer only where the repo already has one.

```python
# the route only wires
@router.post("/orders", response_model=OrderRead, status_code=status.HTTP_201_CREATED)
async def create_order(data: OrderCreate, db: DBSession, user: CurrentUser) -> OrderRead:
    return await orders.create(db, data, user_id=user.id)
```

Every route declares what it returns and its status code: `response_model` + `status_code` in FastAPI, an output type in Node. Never return a database row as it is.

## Input

Check everything that comes off the wire once, at the route, with a schema: body, query, path, headers, uploads. After that the service trusts its typed arguments.

```ts
// BAD: the schema already checked this; the service checks again
export async function logWeight(userId: string, weightKg: number) {
  if (!Number.isFinite(weightKg) || weightKg < 20) throw new ApiError(400, ...);

// GOOD: one check, at entry
router.post("/weights", async (req, res) => {
  const input = NewWeight.parse(req.body);
  res.status(201).json(await logWeight(req.user.id, input));
});
```

- **Sort and filter fields** come from an allow-list that maps a name to a column.
- **PATCH:** a field left out means "leave it"; `null` means "clear it". Refuse `null` for a column that cannot be empty.
- **Limits at the edge:** a body size limit, a maximum page size, a maximum string length on every text field.

## Auth and scoping

Sign-in is checked once per router, not per route. A public route lives in its own router, so "no auth" is something you can see.

```python
router = APIRouter(prefix="/orders", dependencies=[Depends(current_user)])

# BAD: finds the row by id alone, so any signed-in user reads any order
order = await db.get(Order, order_id)

# GOOD: the owner is part of the query
order = await db.scalar(select(Order).where(Order.id == order_id, Order.user_id == user.id))
if order is None:
    raise OrderNotFound()
```

- **Every query on owned data filters by the signed-in user or tenant.** The id comes from the session, never from the body or the URL.
- **Someone else's row answers 404**, not 403. A 403 confirms the id exists.
- **Acting on another user's data** (a trainer on a client, an admin on a member) checks the relationship in the database first.
- **Roles and "is active" are read from the database on each request**, so removing access works at once.
- **Sign-in errors never say which part was wrong.** One message for unknown email, wrong password and disabled account.
- **Machine callers** (cron, another service) send a shared secret, compared in constant time.

## Errors

A service raises a named error that carries its status. One handler turns every error into the response. Routes have no `try`.

```python
# orders/exceptions.py
class OrderNotFound(HTTPException):
    def __init__(self) -> None:
        super().__init__(status.HTTP_404_NOT_FOUND, "Order not found")
```

- **One body for every error: `{code, message, fields?}`.** `code` is a fixed word the client can branch on; `message` is for a person, in the app's language; `fields` holds one message per bad field.
- **An unexpected error is logged once, with its stack, in the last handler**, and answers 500 with a fixed message. Nothing from the exception reaches the client.
- **Catch only to handle, clean up, or add context and raise again.** Never return an empty list or a default because a query failed.

## Transactions

One request that writes is one transaction. The service opens it and commits; a route never commits.

```ts
// BAD: two writes, the second can fail alone
await db.update(projects).set(...);
await db.insert(tickets).values(...);

// GOOD: both or neither; helpers take the tx
await db.transaction(async (tx) => {
  const [counter] = await tx.update(projects).set(...).returning();
  await tx.insert(tickets).values(...);
  await recordChange(tx, ...);
});
```

- **No network call inside an open transaction.** Call first, then write.
- **A file stored before its row is saved** is deleted again if the write fails, and the error is raised again.
- **A number that must not repeat** (a counter, a balance) is changed under a row lock, not read and then written.

## Config

One settings module, read once at start. Everything else imports it.

```python
class Settings(BaseSettings):
    database_url: SecretStr
    jwt_secret: SecretStr          # no default: a missing secret stops the start

@lru_cache
def get_settings() -> Settings:
    return Settings()
```

A secret never has a default value, not even for local work: that goes in `.env`. A secret is unwrapped in the one place that uses it.

## Outbound HTTP

Every call to another server sets a timeout and checks the status. Treat the answer as outside input: parse it with a schema before you use it. Decide what failure means for the caller, a named 502 or 503 or a stored older value, and write that choice down in the code that makes it. Build long-lived clients once at start, not per request.

## Lists

- **A list answers with an object, never a bare array**: `{items, total, page, size}`, or `{items, nextCursor}` for an endless feed.
- **Page and size are one shared dependency or schema**, with the size clamped.
- **Every list has a fixed order that ends in the id**, so pages do not shift.

## Scheduled and background work

No timers inside the web process. Scheduled work is a service function, run by an outside scheduler through a secret-guarded `/internal/...` route or a command. It must be safe to run twice. Work fired after the response is for things nobody waits on, and its failure is logged, never dropped.

## Rules

1. **Always keep routes thin** — parse, call one service function, shape the answer.
2. **Always declare each route's response schema and status code** — never return a database row.
3. **Always validate outside input once, at entry** — never again in the service.
4. **Always check sign-in at the router** — public routes go in their own router.
5. **Never call FastAPI's `app.mcp()` without `auth=`** — router and global dependencies do not cover MCP tools.
6. **Always put the signed-in user or tenant in the query** for owned data — a row the caller does not own answers 404.
7. **Always read roles from the database**, not from the token.
8. **Always raise named errors from the service** — one handler builds the response; no `try` in routes.
9. **Never send an exception's text, a stack or a query to the client.**
10. **Never swallow an error** — no empty catch, no default returned in place of a failure.
11. **Always wrap writes that belong together in one transaction**, owned by the service.
12. **Never make a network call inside a transaction.**
13. **Always read config from the settings module** — never the environment directly — and never give a secret a default.
14. **Always set a timeout on outbound calls**, and parse what comes back.
15. **Never return a bare array from a list**, and always clamp the page size.
16. **Never run timers in the web process** — scheduled work is an outside trigger on an idempotent function.
