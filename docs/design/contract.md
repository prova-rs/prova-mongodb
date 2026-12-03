# Contract

This document states what `prova-mongodb` guarantees to the projects that depend on it. It is the
package's spec.

Each normative statement carries a `<!-- claim: id -->` anchor. A proof in `tests/` names the claims
it proves with `covers`. `prova attest` fails on a claim that no passing proof covers, and `prova
specs backfill` fails on a proof that no claim backs.

## Provisioning

<!-- claim: provisions-a-resource -->
`require("mongodb").container(ctx, opts)` starts a MongoDB container and returns a table with three
fields: `client`, `url` and `container`.

<!-- claim: ready-when-returned -->
`container` returns a server that is ready: the first command a test sends is answered, with no
wait or retry in the test.

<!-- claim: host-url -->
`url` is `mongodb://127.0.0.1:PORT/DATABASE`, where `PORT` is the host port Docker mapped to the
container's port 27017. This is the address to hand an application under test that runs on the
host.

<!-- claim: database-option -->
`opts.database` names the database that `url` and the client use. Without it, both use `prova`.

<!-- claim: image-options -->
Without options, the package runs `mongo:7`. `opts.tag` picks another tag of the `mongo` image, and
`opts.image` names a whole image reference, tag included.

Teardown is Prova's: the container is tied to `ctx`, and `prova.containerized` removes it when the
fixture's scope ends.

## Documents and queries

The client runs `mongosh` inside the container, so it needs nothing installed on the host.

<!-- claim: lua-tables-as-json -->
Documents and queries are Lua tables. Strings, numbers, booleans, nested tables and arrays (tables
keyed `1..n`) reach MongoDB as the matching JSON values, and come back the same way. Strings keep
quotes, backslashes, newlines, tabs and non-ASCII characters intact, both as stored values and as
query values.

<!-- claim: empty-table-is-object -->
An empty Lua table is an empty JSON object, never an array. As a query, `{}` matches every document;
as a field value, it's stored as an empty embedded document.

## The client

<!-- claim: insert-one-returns-id -->
`client:insert_one(coll, doc)` inserts a document and returns its `_id`. An explicit scalar `_id`
comes back as itself. A generated ObjectId comes back as `{ ["$oid"] = "HEX" }`.

<!-- claim: insert-many-returns-ids -->
`client:insert_many(coll, docs)` inserts the documents and returns their `_id`s in order.

<!-- claim: find -->
`client:find(coll, query)` returns the list of documents that match `query`. Without `query`, it
returns every document in the collection.

<!-- claim: find-one -->
`client:find_one(coll, query)` returns the first document that matches `query`, or `nil` when none
does.

<!-- claim: count -->
`client:count(coll, query)` returns how many documents match `query`, as a number. Without `query`,
it counts the whole collection.

<!-- claim: delete-many -->
`client:delete_many(coll, query)` deletes the documents that match `query` and returns how many it
deleted. Without `query`, it empties the collection.

<!-- claim: drop -->
`client:drop(coll)` drops a collection and returns `true` when the collection existed, `false` when
it didn't.

<!-- claim: eval -->
`client:eval(js)` evaluates any JavaScript in `mongosh` against the client's database and returns
its output with trailing whitespace removed.

<!-- claim: ping -->
`client:ping()` returns `"1"` while the server is up.
