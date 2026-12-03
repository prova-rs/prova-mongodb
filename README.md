# prova-mongodb

A MongoDB package for [Prova](https://github.com/prova-rs/prova): it provisions a MongoDB database
for a test and drives it over the `mongosh` CLI, with no native code.

A **docker-exec** package. It provisions an ephemeral `mongo` container, waits
for readiness, and drives the CLI already in the image (`mongosh`) — all through Prova's
`prova.containerized` + `container:run` SDK. Documents and queries are plain Lua tables (encoded to
JSON on the way in, EJSON-parsed on the way out).

## Use it

Declare the package in your `prova.toml` (prova 0.30 or later):

```toml
[dependencies]
mongodb = "prova-rs/prova-mongodb@v1"   # org/repo shorthand (fetched, pinned, cached)
```

Then in a test:

```lua
local mongodb = require("mongodb")

local db = prova.fixture("mongodb", Scope.File, function(ctx)
  return mongodb.container(ctx, { database = "orders" })   -- provisions, waits, attaches a client
end)

prova.group("example", { requires = { "docker" } }, function(g)
  g:test("stores and reads a document", function(t)
    local c = t:use(db).client
    c:insert_one("items", { _id = 1, name = "alpha" })
    t:expect(c:count("items")):equals(1)
    t:expect(c:find_one("items", { _id = 1 }).name):equals("alpha")
  end)
end)
```

Hand `r.url` (a `mongodb://…` endpoint) to the app under test via its env, and assert the effect
either through the app's API (black-box) or directly with the client here.

## API

`mongodb.container(ctx, opts?)` → `{ client, url, container }`

- `url` — `mongodb://127.0.0.1:<port>/<database>`, the endpoint for the app under test.
- `container` — the Docker handle (`:host_port`, `:run`, `:logs`, …).
- `client` — the docker-exec client:
  - `insert_one(coll, doc)` / `insert_many(coll, docs)` — insert; return the inserted `_id`(s).
  - `find(coll, query?)` / `find_one(coll, query?)` — read documents (query defaults to match-all).
  - `count(coll, query?)` — count documents.
  - `delete_many(coll, query?)` — delete; returns the deleted count.
  - `drop(coll)` — drop a collection.
  - `eval(js)` — evaluate arbitrary JS (escape hatch).

`opts`: `database` (default `prova`), plus `tag` (default `7`), `image` (a whole reference such as
`mongo:8`), and `timeout`, the `prova.containerized` options. Don't combine `image` and `tag`: prova
ignores `tag` when `image` is set.

## Requirements

Docker at test time. Gate tests with `requires = { "docker" }` so they skip cleanly where the daemon
is absent.

## Design

The package's contract lives in [`docs/design/contract.md`](docs/design/contract.md), declared as
Prova's spec source in `prova.toml`. Each normative statement there carries a `<!-- claim: id -->`
anchor, and each proof in `tests/` names the claims it proves with `covers`. CI fails if a claim
has no passing proof, or a proof has no claim.

## Develop

```bash
prova                           # run tests/ against ./mongodb.lua (needs Docker)
prova package lint mongodb.lua  # check the namespacing grammar
prova attest                    # every claim proven by a proof that passed in the last run
prova specs backfill            # every proof backed by a claim
```

When you change the API, update the contract first, then the proof that covers the claim, then the
code.

MIT licensed.
