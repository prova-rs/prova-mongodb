-- The prova-mongodb proof suite: each claim in docs/design/contract.md, proven against a real
-- MongoDB container through the docker-exec client, the way a consumer uses it. Requires docker;
-- skips otherwise.
--
-- Each proof names the claims it proves with `covers`, so `prova attest` can check that every claim
-- was proven and `prova specs backfill` that every proof is backed by a claim.

local mongodb = require("mongodb")
local C = "docs/design/contract.md#"
local DOCKER = { "docker" }

local db = prova.fixture("mongodb", Scope.File, function(ctx)
  return mongodb.container(ctx, { database = "orders" })
end)

prova.test("container returns a client, a url and the container, ready to answer", {
  requires = DOCKER,
  covers = { C .. "provisions-a-resource", C .. "ready-when-returned", C .. "ping" },
}, function(t)
  local r = t:use(db)
  t:expect(type(r.client)):equals("table")
  t:expect(type(r.url)):equals("string")
  t:expect(r.container):never():is_nil()
  -- The first call after container() returns, with no wait or retry of our own.
  t:expect(r.client:ping()):equals("1")
end)

prova.test("the url is the host's mapped port for 27017, and names the database", {
  requires = DOCKER,
  covers = { C .. "host-url", C .. "database-option" },
}, function(t)
  local r = t:use(db)
  local port, database = r.url:match("^mongodb://127%.0%.0%.1:(%d+)/(%w+)$")
  t:expect(port, "url is mongodb://127.0.0.1:PORT/DATABASE"):never():is_nil()
  t:expect(tonumber(port)):equals(tonumber(r.container:host_port(27017)))
  t:expect(database):equals("orders")
  -- The client talks to the same database the url names.
  t:expect(r.client:eval("db.getName()")):equals("orders")
end)

prova.test("without opts.database, the url and the client use prova; the default image is mongo:7", {
  requires = DOCKER,
  covers = { C .. "database-option", C .. "image-options" },
}, function(t)
  local r = mongodb.container(t)
  t:expect(r.url):matches("/prova$")
  t:expect(r.client:eval("db.getName()")):equals("prova")
  t:expect(r.client:eval("db.version()")):matches("^7%.")
end)

prova.test("opts.tag and opts.image choose another image", {
  requires = DOCKER,
  covers = { C .. "image-options" },
}, function(t)
  local by_tag = mongodb.container(t, { tag = "8" })
  t:expect(by_tag.client:eval("db.version()")):matches("^8%.")

  local by_image = mongodb.container(t, { image = "mongo:8" })
  t:expect(by_image.client:eval("db.version()")):matches("^8%.")
end)

prova.test("insert, count, find and delete round-trip", {
  requires = DOCKER,
  covers = { C .. "find", C .. "find-one", C .. "count", C .. "delete-many" },
}, function(t)
  local c = t:use(db).client
  c:drop("items")

  c:insert_many("items", {
    { _id = 1, name = "alpha", qty = 3 },
    { _id = 2, name = "beta", qty = 7 },
    { _id = 3, name = "beta", qty = 9 },
  })

  t:expect(c:count("items")):equals(3)
  t:expect(c:count("items", { name = "beta" })):equals(2)
  t:expect(c:count("items", { name = "nope" })):equals(0)

  local doc = c:find_one("items", { _id = 1 })
  t:expect(doc.name):equals("alpha")
  t:expect(doc.qty):equals(3)
  t:expect(c:find_one("items", { _id = 999 })):is_nil()

  t:expect(#c:find("items")):equals(3)
  local betas = c:find("items", { name = "beta" })
  t:expect(#betas):equals(2)
  for _, b in ipairs(betas) do t:expect(b.name):equals("beta") end

  t:expect(c:delete_many("items", { name = "beta" })):equals(2)
  t:expect(c:count("items")):equals(1)
  -- No query empties the collection.
  t:expect(c:delete_many("items")):equals(1)
  t:expect(c:count("items")):equals(0)
  c:drop("items")
end)

prova.test("insert_one returns the id: an explicit scalar as itself, a generated one as $oid", {
  requires = DOCKER,
  covers = { C .. "insert-one-returns-id" },
}, function(t)
  local c = t:use(db).client
  c:drop("ids")
  t:expect(c:insert_one("ids", { _id = 42, kind = "explicit" })):equals(42)
  t:expect(c:insert_one("ids", { _id = "k", kind = "string id" })):equals("k")
  local generated = c:insert_one("ids", { kind = "generated" })
  t:expect(type(generated)):equals("table")
  t:expect(generated["$oid"]):matches("^%x+$")
  -- The returned id finds the stored document.
  t:expect(c:find_one("ids", { kind = "generated" })._id["$oid"]):equals(generated["$oid"])
  c:drop("ids")
end)

prova.test("insert_many returns the inserted ids in order", {
  requires = DOCKER,
  covers = { C .. "insert-many-returns-ids" },
}, function(t)
  local c = t:use(db).client
  c:drop("ordered")
  local ids = c:insert_many("ordered", { { _id = "c" }, { _id = "a" }, { _id = "b" } })
  t:expect(ids):equals({ "c", "a", "b" })
  c:drop("ordered")
end)

prova.test("drop reports whether the collection existed", {
  requires = DOCKER,
  covers = { C .. "drop" },
}, function(t)
  local c = t:use(db).client
  c:insert_one("droppable", { _id = 1 })
  t:expect(c:drop("droppable")):is_true()
  t:expect(c:count("droppable")):equals(0)
  t:expect(c:drop("droppable")):is_false()
end)

prova.test("Lua values reach MongoDB as JSON and come back intact", {
  requires = DOCKER,
  covers = { C .. "lua-tables-as-json" },
}, function(t)
  local c = t:use(db).client
  c:drop("fidelity")
  local tricky = 'he said "hi"\nsecond line\ttabbed \\ back — unicode: ✓'
  c:insert_one("fidelity", {
    _id = 1, note = tricky, n = 2.5, flag = true, off = false,
    nested = { a = { b = "deep" } }, tags = { "x", "y", "z" },
  })
  local back = c:find_one("fidelity", { _id = 1 })
  t:expect(back.note):equals(tricky)
  t:expect(back.n):equals(2.5)
  t:expect(back.flag):is_true()
  t:expect(back.off):is_false()
  t:expect(back.nested.a.b):equals("deep")
  t:expect(back.tags):equals({ "x", "y", "z" })
  -- As QUERY values, not just stored ones: MongoDB saw a real array and a real boolean.
  t:expect(c:count("fidelity", { note = tricky })):equals(1)
  t:expect(c:count("fidelity", { flag = true })):equals(1)
  t:expect(c:eval('db.fidelity.countDocuments({ tags: { $size: 3 } })')):equals("1")
  t:expect(c:eval('db.fidelity.countDocuments({ flag: { $type: "bool" } })')):equals("1")
  c:drop("fidelity")
end)

prova.test("an empty table is an empty object, as a query and as a value", {
  requires = DOCKER,
  covers = { C .. "empty-table-is-object" },
}, function(t)
  local c = t:use(db).client
  c:drop("empties")
  c:insert_many("empties", { { _id = 1, meta = {} }, { _id = 2 } })
  t:expect(c:count("empties", {})):equals(2)
  t:expect(#c:find("empties", {})):equals(2)
  t:expect(c:eval('db.empties.countDocuments({ meta: { $type: "object" } })')):equals("1")
  t:expect(c:eval('db.empties.countDocuments({ meta: { $type: "array" } })')):equals("0")
  c:drop("empties")
end)

prova.test("eval is the JS escape hatch", {
  requires = DOCKER,
  covers = { C .. "eval" },
}, function(t)
  local c = t:use(db).client
  t:expect(c:eval("1 + 1")):equals("2")
  t:expect(c:eval("'padded' + ' '.repeat(3)")):equals("padded")
end)
